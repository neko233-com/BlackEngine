#requires -Version 7.5
# WANGWBC1 orchestration only. Module selection, graph/bytecode inspection,
# inventory generation and update compatibility all run in ModulePack.wang.
param(
    [Parameter(Mandatory)][string]$Source,
    [string]$Out,
    [ValidateSet('Archive','Plan','Build','Init','Verify','CheckUpdate')][string]$Action='Archive',
    [ValidateSet(1)][int]$Format=1,
    [ValidateSet('server','android','ios')][string]$Target='server',
    [ValidateSet('windows','macos','linux','android','ios','web','server')][string]$Platform='server',
    [ValidateSet('default','disabled','low','medium','high')][string]$StripLevel='default',
    [string]$Candidate,
    [string]$PlayerEntry,
    [switch]$Development,
    [string]$PlayerScene,
    [ValidateRange(1,4)][int]$Speed=1,
    [switch]$DryRun,
    [ref]$CacheStatus,
    [string]$WangExe,
    [ref]$BuildTimings,
    [object]$CacheLease
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
$engine=Split-Path -Parent $PSScriptRoot
$Target=$Target.ToLowerInvariant()
$installed=(Get-BeInstalledBundle) -or [IO.File]::Exists("$engine/distribution.json")
if ($installed) {
    $app=Get-BeInstalledApp 'module-pack'
    if (!$app) {throw 'ModulePack unavailable. Use an intact Full desktop installation.'}
}
# The native tool reads plans and inventories without a compiler or installation step.
if (!$installed -or $Action -notin 'Plan','Verify','CheckUpdate') { $wang=Get-Wang -WangExe $WangExe }
if ($env:BE_WANGLIB_FORMAT -and $env:BE_WANGLIB_FORMAT -ne '1') {
    throw 'Only wanglib/1 WANGWBC1 is supported. Remove obsolete BE_WANGLIB_FORMAT.'
}
$Source=(Get-Item -LiteralPath $Source -Force).FullName
if ($Out) { $Out=[IO.Path]::GetFullPath($Out,(Get-Location).Path) }
if ($Action -eq 'Archive' -and $DryRun) {
    $argsList=@('build-lib',$Source)
    if ($Out) { $argsList+=@('-o',$Out) }
    return [pscustomobject]@{Wang=$wang;Source=$Source;Out=$Out;Format=1;Magic='WANGWBC1';Args=$argsList+@('--target',$Target)}
}
if ($DryRun) { throw 'Use Plan for a project dry run' }
function Assert-LocalModuleFile([string]$Path,[long]$Limit) {
    $item=Get-Item -LiteralPath $Path -Force
    if ($item.PSIsContainer -or $item.Length -lt 1 -or $item.Length -gt $Limit -or
        ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Linked, empty or oversized module input: $Path" }
}
function Assert-ModuleSet([string]$Dir) {
    $folder=Get-Item -LiteralPath $Dir -Force
    if (!$folder.PSIsContainer -or $folder.LinkType) { throw "Invalid module directory: $Dir" }
    Assert-LocalModuleFile "$Dir/gameplay.wanglib" 16MB
    Assert-LocalModuleFile "$Dir/gameplay.pack.json" 1MB
    Assert-LocalModuleFile "$Dir/modules.json" 4MB
}
function Get-ModuleWebDigest([string]$Dir) {
    # Either the three files on their own or a complete Web player.
    foreach ($name in 'index.html','gameplay.wasm','gameplay.mjs','game.mjs') {
        if ([IO.Path]::Exists("$Dir/$name")) {
            Assert-LocalModuleFile "$Dir/index.html" 1MB
            Assert-LocalModuleFile "$Dir/gameplay.wasm" 256MB
            return Get-BeSha256File "$Dir/gameplay.wasm"
        }
    }
    return '-'
}
function Invoke-ModuleTool([string[]]$Argv) {
    $reason=''
    if ($BuildTimings) { $callTimer=[Diagnostics.Stopwatch]::StartNew() }
    # The installed runtime writes only inside the private build cache.
    if($installed){Push-Location -LiteralPath (Get-BeCacheRoot)}
    try {
        $lines=@(Invoke-BeProcess $tool $Argv 45 -SlotWaitSeconds 20 | ForEach-Object {
            if ($_ -like '{"ok":false,*') { $reason=($_|ConvertFrom-Json -DateKind String).error }
            $_
        })
    } catch {
        if ($reason) { throw "Module preflight rejected: $reason" }
        throw
    } finally {if($installed){Pop-Location}}
    $json=@($lines|Where-Object { $_ -like '{*}' })
    if ($json.Count -ne 1) { throw 'Expected a single module report' }
    if ($BuildTimings) {
        $timings[$Argv[0]]+=$callTimer.Elapsed.TotalMilliseconds
        $timings.calls++
    }
    return $json[0]
}
function Invoke-ArchiveCompiler([string]$InputDirectory,[string]$Image,[string]$WbcTarget,[switch]$Player) {
    if ($BuildTimings) { $compileTimer=[Diagnostics.Stopwatch]::StartNew() }
    $arguments=@('build-lib',$InputDirectory,'-o',$Image,'--target',$WbcTarget)
    if ($Player) { $arguments+='--strip-editor' }
    Invoke-BeProcess $wang $arguments 180 -SlotWaitSeconds 30 | ForEach-Object { Write-Verbose $_ }
    if ($BuildTimings) { $timings.compile+=$compileTimer.Elapsed.TotalMilliseconds }
    Assert-LocalModuleFile $Image 16MB
    Assert-LocalModuleFile ([IO.Path]::ChangeExtension($Image,'pack.json')) 1MB
}
function Publish-ModuleData([string]$From,[string]$To) {
    $parent=[IO.Path]::GetDirectoryName($To)
    [void][IO.Directory]::CreateDirectory($parent)
    if ((Get-Item -LiteralPath $parent -Force).LinkType -or
        ([IO.Path]::Exists($To) -and (Get-Item -LiteralPath $To -Force).LinkType)) { throw "Refusing linked module output: $To" }
    $file=Join-Path $parent ('.be-wbc-'+[guid]::NewGuid().ToString('N'))
    try {
        [IO.File]::Copy($From,$file,$false)
        [IO.File]::Move($file,$To,$true)
    } finally { [IO.File]::Delete($file) }
}
function Copy-ModuleSet([string]$From,[string]$To) {
    foreach ($name in 'gameplay.wanglib','gameplay.pack.json','modules.json') {
        [IO.File]::Copy("$From/$name","$To/$name",$false)
    }
}
function Copy-PlayerLibrary($Item,[string]$Profile) {
    # The catalog returns the official source, never a project-provided path.
    # Only local files reachable from its declared entry cross this boundary.
    $indirect=$Item.state -ceq 'indirect' -and $Item.alias -cin 'vfx','rendergraph'
    $sibling=($Item.alias -ceq 'srp' -and $Item.requires -ceq 'rendergraph' -and $Item.source -ceq 'packages/BlackEngine-SRP') -or
             ($Item.alias -ceq 'vfx_graph' -and $Item.requires -ceq 'vfx' -and $Item.source -ceq 'packages/BlackEngine-VFXGraph')
    if ($Item.alias -cnotmatch '\A[a-z][a-z0-9_]*\z' -or $Item.scope -cne 'path' -or
        ($Item.state -cne 'declared' -and !$indirect) -or !$Item.playerCandidate -or ($Item.requires -and !$sibling) -or
        $Item.source -cnotmatch '\Apackages/([a-z0-9-]+|DesktopPetFramework|BlackEngine-(?:APV|Dungeon2D|LipSync|Live2D|Occlusion|PostFX|RenderGraph|SRP|Vegetation|VFXGraph))\z') {
        throw 'Invalid Player library selection'
    }
    $folder=$Matches[1]
    $sourceDir=Join-Path $engine $Item.source
    foreach ($dir in "$engine/packages",$sourceDir,"$sourceDir/src") {
        $directory=Get-Item -LiteralPath $dir -Force
        if (!$directory.PSIsContainer -or $directory.LinkType) { throw "Linked Player library: $dir" }
    }
    Assert-LocalModuleFile "$sourceDir/wang.toml" 256KB
    if ($sibling) {
        # The compiler's portable root must enclose both packages. Copy
        # only the Wang catalog's exact files, then verify the single graph
        # at the common $lib root before the normal cache/build steps.
        $files=@($Item.stagedFiles)
        if ($files.Count -notin 1,2 -or $files[0] -cne $Item.entry) { throw "Unexpected library entry: $folder" }
    } else {
        $dependency=& "$PSScriptRoot/package-graph.ps1" -Path $sourceDir -WangExe $wang -Portable | ConvertFrom-Json -Depth 80
        if ($dependency.graph.entry.file -cne $Item.entry -or $dependency.graph.entry.root -cne '.') { throw "Unexpected library entry: $folder" }
        $files=foreach ($row in $dependency.graph.modules) {
            $module=$row.identity
            if ($module.kind -ceq 'embedded') { continue }
            if ($module.kind -cne 'local' -or $module.root -cne '.') { throw "External import in Player library: $folder" }
            $module.file
        }
    }
    $dest="$Profile/vendor/$folder"
    if ([IO.Path]::Exists($dest)) { throw "Duplicate Player library: $folder" }
    [void][IO.Directory]::CreateDirectory("$dest/src")
    [IO.File]::Copy("$sourceDir/wang.toml","$dest/wang.toml")
    foreach ($file in $files) {
        if ($file -cnotmatch '\Asrc/[A-Za-z0-9_-]+\.wang\z') { throw "External import in Player library: $folder" }
        $path=Join-Path $sourceDir $file
        Assert-LocalModuleFile $path 4MB
        [IO.File]::Copy($path,(Join-Path $dest $file))
    }
    if ($indirect) { return }
    return $Item.alias+' = { path = "vendor/'+$folder+'" }'
}
function Publish-ArchivePair([string]$Image,[string]$To) {
    # The generic archive interface uses two adjacent names. Serialize writers,
    # stage on the same volume and roll back the sidecar if the image swap fails.
    $dir=[IO.Path]::GetDirectoryName($To)
    $report=[IO.Path]::ChangeExtension($To,'pack.json')
    if ([IO.Directory]::CreateDirectory($dir).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Refusing linked archive output' }
    $name='BlackEngineWbc_'+(Get-BeSha256Text $To.ToUpperInvariant())
    $mutex=[Threading.Mutex]::new($false,$name)
    $held=$false
    $tempDir=Join-Path $dir ('.be-archive-'+[guid]::NewGuid().ToString('N'))
    try {
        try { $held=$mutex.WaitOne(15000) } catch [Threading.AbandonedMutexException] { $held=$true }
        if (!$held) { throw 'Timed out waiting for archive output' }
        foreach ($dest in $To,$report) {
            if ([IO.Path]::Exists($dest) -and ([IO.Directory]::Exists($dest) -or
                ([IO.File]::GetAttributes($dest) -band [IO.FileAttributes]::ReparsePoint))) { throw "Invalid archive destination: $dest" }
        }
        $replace=[IO.File]::Exists($To)
        if ($replace -ne [IO.File]::Exists($report)) { throw 'Incomplete existing archive pair. Choose a fresh output name.' }
        [void][IO.Directory]::CreateDirectory($tempDir)
        [IO.File]::Copy($Image,"$tempDir/next.wanglib")
        [IO.File]::Copy([IO.Path]::ChangeExtension($Image,'pack.json'),"$tempDir/next.pack")
        if ($replace) { [IO.File]::Replace("$tempDir/next.pack",$report,"$tempDir/last.pack",$true) }
        else { [IO.File]::Move("$tempDir/next.pack",$report) }
        try { [IO.File]::Move("$tempDir/next.wanglib",$To,$replace) }
        catch {
            if ($replace) { [IO.File]::Move("$tempDir/last.pack",$report,$true) }
            else { [IO.File]::Delete($report) }
            throw
        }
        [IO.File]::Delete("$tempDir/last.pack")
    } finally {
        if ($held) { $mutex.ReleaseMutex() }
        $mutex.Dispose()
        if ([IO.Directory]::Exists($tempDir)) {
            [IO.File]::Delete("$tempDir/next.wanglib")
            [IO.File]::Delete("$tempDir/next.pack")
            if ([IO.File]::Exists("$tempDir/last.pack")) { Write-Warning "Archive rollback requires recovery from $tempDir/last.pack" }
            else { [IO.Directory]::Delete($tempDir) }
        }
    }
}
$cacheBase=Join-Path (Get-BeCacheRoot) 'wbc1'
$toolOut="$engine/build/module-tools"
$toolCache=@{}
if ($CacheLease) {
    # The focused benchmark must not replace the user's compiler or WBC slots.
    $owner=Join-Path $CacheLease.FullName '.be-owner'
    if ($CacheLease.Lease -isnot [IO.FileStream] -or !$CacheLease.Lease.CanWrite -or
        $CacheLease.Lease.Name -cne $owner) { throw 'Expected an active build cache lease' }
    $cacheBase=Join-Path $CacheLease.FullName 'wbc1'
    Assert-BeWbcCacheRoot $cacheBase
    $toolOut=Join-Path $CacheLease.FullName 'module-tools'
    $toolCache.CacheRoot=Join-Path $CacheLease.FullName 'tool-cache'
}
if ($BuildTimings) {
    if ($Action -ne 'Build') { throw 'BuildTimings requires a gameplay archive build' }
    $timings=[ordered]@{tool=0.0;calls=0;stage=0.0;libraries=0.0;graph=0.0;key=0.0;probe=0.0;compile=0.0;manifest=0.0;verify=0.0}
    $toolTimer=[Diagnostics.Stopwatch]::StartNew()
}
if ($installed) {
    $tool=$app.path
} else {
    $built=Invoke-BeBuildBin -Wang $wang -Entry "$engine/src/tools/ModulePack.wang" -Root $engine -OutDir $toolOut -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 150 -SlotWaitSeconds 30 -RequireOwnership @toolCache
    $tool=$built.Exe.FullName
}
if ($BuildTimings) { $timings.tool=$toolTimer.Elapsed.TotalMilliseconds }
if ($Action -in 'Verify','CheckUpdate') {
    $snapshot=$null
    try {
        if ([IO.File]::Exists($Source)) {
            $snapshot=New-BeRunCache
            if ([IO.Path]::GetExtension($Source) -eq '.exe') {
                Assert-LocalModuleFile $Source 256MB
                $receipt=Invoke-ModuleTool @('read-windows',$Source,$snapshot.FullName)
            } else {
                Assert-LocalModuleFile $Source 2GB
                . "$PSScriptRoot/player-boundary.ps1"
                $id=Copy-BeMobileModuleSet $Source $snapshot.FullName
                $receipt=Invoke-ModuleTool @('verify',$snapshot.FullName)
                $parsed=$receipt|ConvertFrom-Json -DateKind String
                if ($parsed.platform -cne $id.Platform -or $parsed.applicationId -cne $id.ApplicationId -or
                    $parsed.version -cne $id.Version -or $parsed.build -ne $id.Build) {
                    throw 'Player package identity differs from the module inventory'
                }
            }
            if ($Action -eq 'Verify') { return $receipt }
            $Source=$snapshot.FullName
        }
        Assert-ModuleSet $Source
        $baseWeb=Get-ModuleWebDigest $Source
        if ($Action -eq 'Verify') { return Invoke-ModuleTool @('verify',$Source,$baseWeb) }
        $next=(Get-Item -LiteralPath $Candidate -Force).FullName
        Assert-ModuleSet $next
        return Invoke-ModuleTool @('check-update',$Source,$next,$baseWeb,(Get-ModuleWebDigest $next))
    } finally { if ($snapshot) { Close-BeRunCache $snapshot } }
}
$lease=New-BeRunCache
try {
    $temp=$lease.FullName
    if ($Action -eq 'Archive') {
        # Keep the CLI default path for generic non-player library callers.
        $file="$temp/verified.wanglib"
        Invoke-ArchiveCompiler $Source $file $Target
        $proof=Invoke-ModuleTool @('archive',$file,"$temp/verified.pack.json",$Target) | ConvertFrom-Json -DateKind String
        $pack=Get-Content -LiteralPath "$temp/verified.pack.json" -Raw | ConvertFrom-Json -DateKind String
        if (!$Out) {
            if ($pack.package -cnotmatch '\A[a-zA-Z0-9][a-zA-Z0-9_.-]{0,127}\z') { throw 'Expected a portable package name or -Out' }
            $Out=Join-Path $Source "build/$($pack.package).wanglib"
        }
        if ([IO.Path]::GetExtension($Out) -cne '.wanglib') { throw 'Expected .wanglib output' }
        Publish-ArchivePair $file $Out
        return [pscustomobject]@{Out=$Out;Format=1;Proof=$proof}
    }
    $Platform=$Platform.ToLowerInvariant()
    $StripLevel=$StripLevel.ToLowerInvariant()
    $identity=& "$PSScriptRoot/player-identity.ps1" -Project $Source
    $meta=Get-Content -LiteralPath "$Source/blackengine.project.json" -Raw | ConvertFrom-Json -DateKind String
    $policy='-'
    $policyFile="$Source/game.modules.json"
    if ([IO.Path]::Exists($policyFile)) {
        Assert-LocalModuleFile $policyFile 256KB
        $policy="$temp/game.modules.json"
        [IO.File]::Copy($policyFile,$policy)
    }
    $hostRoots='standard'
    if (($Action -eq 'Init' -or $Platform -eq 'windows') -and [IO.File]::Exists("$Source/src/Duo.wang")) {
        Assert-LocalModuleFile "$Source/src/Duo.wang" 4MB
        if ($Action -eq 'Init') { $Platform='windows' }
        $hostRoots='duo'
    }
    $inputs=@($policy,$meta.gameplay,$Platform,$StripLevel,$identity.applicationId,$identity.version,$hostRoots)
    if ($Action -eq 'Plan') { return Invoke-ModuleTool (@('plan')+$inputs) }
    if ($Action -eq 'Init') {
        if ($policy -ne '-' -or $PlayerEntry -or $StripLevel -ne 'default') { throw 'Initialization requires a project without game.modules.json and no overrides' }
    } elseif (!$Out) { throw 'Build requires a module output directory' }
    $Target=if ($Platform -in 'android','ios') { $Platform } else { 'server' }
    $lib="$temp/lib"
    $payload="$temp/ready"
    [void][IO.Directory]::CreateDirectory("$lib/src")
    [void][IO.Directory]::CreateDirectory($payload)
    # stage already returns the exact plan used by its generated entry.
    # Native Player builds also pin the root WBC bridge contract to the same
    # staged v1/v2 gameplay source, speed and optional VFX stage as the Player entry.
    $stageArgs=@('stage')+$inputs
    $nativePlayerAbi=$PlayerEntry -and $Platform -in 'windows','android','ios','macos','linux'
    $nativeVfxEnabled=$false
    if($nativePlayerAbi){
        $callbacks=[IO.File]::ReadAllText((Join-Path $Source $meta.gameplay))
        $frameVersion=if($callbacks -cmatch '(?m)^[ \t]*pub\s+fn\s+FrameApiVersion\b'){'2'}else{'1'}
        if($Platform -in 'android','ios'){
            $particleSettings=& "$PSScriptRoot/read-particle-settings.ps1" -Project $Source -Sprites:($meta.template -ceq 'demo2d')
            $nativeVfxEnabled=$null -ne $particleSettings -and [bool]$particleSettings.enabled
        }
        $stageArgs+=@('native-player',[string]$meta.template,[string]$Speed,$frameVersion,([string]$nativeVfxEnabled).ToLowerInvariant())
    }
    $stageArgs+=@($lib)
    $plan=Invoke-ModuleTool $stageArgs | ConvertFrom-Json -DateKind String
    [IO.File]::Move("$lib/wang.toml","$temp/gameplay.toml")
    $filter=@{DeferLive2D=$true;Development=$Development;Compiler=$wang}
    if ($plan.managed) { $filter.ModuleFiles=$plan.files }
    if ($PlayerEntry) {
        # The normal Player and the WBC build consume one immutable snapshot.
        $playerFile=Get-Item -LiteralPath $PlayerEntry -Force
        $stage=$playerFile.Directory.Parent.FullName
        if ($Platform -eq 'windows') { $filter.WindowsEmbedHost=$true }
        if ($Platform -eq 'linux') { $filter.LinuxEmbedHost=$true }
        if ($Platform -eq 'macos') { $filter.MacMetalEmbedHost=$true }
        & "$PSScriptRoot/stage-game.ps1" -Project $Source -Stage $stage -Entry $playerFile.FullName -Speed $Speed @filter
        Copy-Item -LiteralPath "$stage/src/project" -Destination "$lib/src/project" -Recurse
        if($Platform -ceq 'web' -and $meta.template -ceq 'demo3d'){
            if(!$PlayerScene){$PlayerScene="$Source/assets/main.scene"}
            $webEntry="$stage/src/WebSession.wang"
            $api2=[IO.File]::ReadAllText($webEntry).Contains('pub fn project_frame_api(')
            & "$PSScriptRoot/stage-hud.ps1" -Entry $webEntry -Gameplay "$stage/src/project/$($meta.gameplay.Substring(4))" -Scene $PlayerScene -Platform web -Development:$Development -Versioned:$api2
        }
        if ($nativePlayerAbi) {
            $stagedCallbacks=[IO.File]::ReadAllText((Join-Path $lib ('src/project/'+$meta.gameplay.Substring(4))))
            $declaresCheckpoint=$stagedCallbacks -cmatch '(?m)^[ \t]*pub\s+fn\s+StateCheckpointVersion\b'
            if ($declaresCheckpoint) {
                if ($frameVersion -cne '2' -or
                    $stagedCallbacks -cnotmatch '(?m)^[ \t]*pub\s+fn\s+StateCheckpointVersion\s*\(\s*\)\s*->\s*int64\s*\{\s*return\s+1\s*;\s*\}' -or
                    $stagedCallbacks -cnotmatch '(?m)^[ \t]*pub\s+fn\s+CaptureState\s*\(\s*session\s*:\s*Session\s*\)\s*->\s*string\b' -or
                    $stagedCallbacks -cnotmatch '(?m)^[ \t]*pub\s+fn\s+RestoreState\s*\(\s*session\s*:\s*Session\s*,\s*snapshot\s*:\s*string\s*\)\s*->\s*bool\b') {
                    throw 'State checkpoint version 1 requires Frame API 2 and both CaptureState and RestoreState callbacks'
                }
                $bridge=if($Platform -ceq 'macos'){'NativePlayerSession'}else{'gameplay.Session'}
                $session=if($Platform -ceq 'macos'){'session.game'}else{'session'}
                $checkpoint=@"

pub fn project_state_checkpoint_api()->int64 { return 1; }
pub fn project_capture_state(session:$bridge)->string { return gameplay.CaptureState($session); }
pub fn project_restore_state(session:$bridge,snapshot:string)->int64 {
    if (gameplay.RestoreState($session,snapshot)) { return 1; }
    return 0;
}
"@
                [IO.File]::AppendAllText("$lib/src/BeGameModules_$Platform.wang",$checkpoint+"`n")
            }
        }
        if($nativePlayerAbi){
            # Ship the same trusted Wang clock in the verified entry graph.
            # Keep optional lighting separate from the 68 gameplay pose values.
            $rootEntry="$lib/src/BeGameModules_$Platform.wang"
            if($meta.template -ceq 'demo3d'){
                if(!$PlayerScene){$PlayerScene="$Source/assets/main.scene"}
                & "$PSScriptRoot/stage-hud.ps1" -Entry $rootEntry -Gameplay "$lib/$($meta.gameplay.Replace('src/','src/project/'))" -Scene $PlayerScene -Platform $Platform -Development:$Development -Versioned:($frameVersion -ceq '2')
            }
            $logSettings=& "$PSScriptRoot/read-logger-settings.ps1" -Project $Source
            if ($stagedCallbacks -cmatch '(?m)^pub fn PlayerLogs\(mask: int64\) -> string') {
                # Drain only on the VM owner thread, after consuming all pose handles.
                $entryText=[IO.File]::ReadAllText($rootEntry)
                $entryText=$entryText -creplace '(pub fn project_create\(\)[^{]+\{)',('$1 gameplay.PlayerLogs('+$logSettings.mask+'); ')
                $entryText+=[char]10+'pub fn project_logs(mask:int64)->string { return gameplay.PlayerLogs(mask); }'+[char]10
                [IO.File]::WriteAllText($rootEntry,$entryText)
            }
            $clock=[IO.File]::ReadAllText("$engine/src/PlayerClock.wang")
            if(!$clock.StartsWith('@Version("1")')){throw 'Unexpected PlayerClock version'}
            $sessionType=if ($Platform -eq 'macos') { 'NativePlayerSession' } else { 'gameplay.Session' }
            $light='0'
            if($meta.template -ceq 'demo3d' -and $meta.PSObject.Properties['render'] -and
                $meta.render.PSObject.Properties['dynamicGi'] -and $meta.render.dynamicGi -eq $true){
                $light=if ($Platform -eq 'macos') { 'session.game.worldRender.indirectRgb' } else { 'session.worldRender.indirectRgb' }
            }
            $body=if ($Platform -in 'android','ios') { $clock.Substring('@Version("1")'.Length) } else { '' }
            [IO.File]::AppendAllText($rootEntry,"`n$body`npub fn project_light(session:$sessionType)->int64 { return $light; }`n")
            if($Platform -in 'android','ios' -and [IO.File]::Exists("$Source/vendor/BlackEngine-Live2D/be-live2d.json")){
                . "$PSScriptRoot/live2d/mobile.ps1"
                if(Get-BeLive2DSelection $Source $stagedCallbacks){
                    Add-BeLive2DFrame $rootEntry ($meta.template -ceq 'demo2d' -and $frameVersion -ceq '2')
                }
            }
        }
        if($nativeVfxEnabled){
            foreach($relative in 'src/BePlayerVfx.wang','src/particles/PlayerEmitter.wang','packages/vfx/src/Vfx.wang'){
                $sourcePath=Join-Path $stage $relative
                $sourceItem=Get-Item -LiteralPath $sourcePath -Force -ErrorAction Stop
                if($sourceItem.PSIsContainer -or $sourceItem.LinkType -or ($sourceItem.Attributes -band [IO.FileAttributes]::ReparsePoint)){
                    throw "Invalid staged internal VFX source: $relative"
                }
                $destination=Join-Path $lib $relative
                [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($destination))
                Copy-Item -LiteralPath $sourceItem.FullName -Destination $destination
            }
        }
        if ([IO.Path]::Exists("$stage/vendor")) { Copy-Item -LiteralPath "$stage/vendor" -Destination $lib -Recurse }
    } else {
        & "$PSScriptRoot/stage-game.ps1" -Project $Source -Stage $lib -ModuleSourcesOnly @filter
    }
    & "$PSScriptRoot/stage-visuals.ps1" -Stage $lib -InventorySource $Source
    if (!$PlayerEntry -and [IO.Path]::Exists("$lib/vendor")) { [IO.File]::Move("$lib/wang.toml","$temp/framework.toml") }
    [IO.File]::Move("$temp/gameplay.toml","$lib/wang.toml")
    if ([IO.Path]::Exists("$lib/vendor")) {
        # Only the exact framework allowed by stage-framework may enter the profile.
        $profile=if ($PlayerEntry) { "$stage/wang.toml" } else { "$temp/framework.toml" }
        $fwLine=Get-Content -LiteralPath $profile | Where-Object { $_ -cmatch '^fw = \{ path = "vendor/Framework233-BlackEngine" \}$' }
        if (!$fwLine) { throw 'Missing staged framework dependency' }
        Add-Content -LiteralPath "$lib/wang.toml" -Value $fwLine -Encoding utf8NoBOM
    }
    $libraries=@()
    if (($plan.managed -or $Action -eq 'Init') -and [IO.File]::Exists("$Source/wang.toml")) {
        Assert-LocalModuleFile "$Source/wang.toml" 256KB
        if ([IO.Path]::Exists("$Source/wang.lock")) { Assert-LocalModuleFile "$Source/wang.lock" 256KB }
        $cacheHome=if ($env:WANG_HOME) { $env:WANG_HOME } else { Join-Path $HOME '.wang' }
        Push-Location $engine
        try {
            $installed=Invoke-ModuleTool @('libraries',$Source,$cacheHome) | ConvertFrom-Json -DateKind String
            $libraries=@($installed.packages)
        } finally { Pop-Location }
        foreach ($item in $libraries) {
            $line=Copy-PlayerLibrary $item $lib
            if ($line) { Add-Content -LiteralPath "$lib/wang.toml" -Value $line -Encoding utf8NoBOM }
        }
    }
    # External projects can live outside the package inspector's read root.
    # Only an exact, verified project mirror selects the engine-owned source.
    if([IO.File]::Exists("$Source/vendor/BlackEngine-Live2D/be-live2d.json")){
        $live=& "$PSScriptRoot/live2d-package.ps1" -Action resolve -Project $Source
        if($live.enabled -and !($libraries | Where-Object alias -CEQ live2d)){
            $item=[pscustomobject]@{alias='live2d';state='declared';scope='path';requires='';playerCandidate=$true
                source='packages/BlackEngine-Live2D';entry='src/Live2D.wang'}
            $line=Copy-PlayerLibrary $item $lib
            Add-Content -LiteralPath "$lib/wang.toml" -Value $line -Encoding utf8NoBOM
            $libraries+=$item
        }
    }
    $graph="$temp/portable.json"
    if ($BuildTimings) { $graphTimer=[Diagnostics.Stopwatch]::StartNew() }
    . "$PSScriptRoot/player-boundary.ps1"
    $resolved=& "$PSScriptRoot/package-graph.ps1" -Path $lib -Portable -OutFile $graph -WangExe $wang | ConvertFrom-Json -Depth 80 -DateKind String
    Assert-BePlayerGraph $resolved
    if ($BuildTimings) { $timings.graph=$graphTimer.Elapsed.TotalMilliseconds }
    if ($Action -eq 'Init') {
        $draft="$temp/draft.json"
        $report=Invoke-ModuleTool (@('init')+$inputs+@($graph,$draft))
        Assert-LocalModuleFile $draft 256KB
        $pending=Join-Path $Source ('.be-modules-'+[guid]::NewGuid().ToString('N')+'.tmp')
        try {
            [IO.File]::Copy($draft,$pending,$false)
            [IO.File]::Move($pending,$policyFile,$false)
        } finally { [IO.File]::Delete($pending) }
        return $report
    }
    $image="$payload/gameplay.wanglib"
    # Never reuse a pre-projection WBC image, even if the CLI binary and
    # project sources have not changed since its last build.
    $hostKey=[Runtime.InteropServices.RuntimeInformation]::RuntimeIdentifier+'|--strip-editor'
    $compiler=Get-BeSha256File $wang
    $keyArgs=$inputs+@($graph,$lib,$compiler,$hostKey)
    # One replaceable slot per application, platform and effective level.
    # Rehash both artifacts after copying, then re-check the actual WBC.
    $slotName=Get-BeSha256Text "$($identity.applicationId)|$Platform|$($plan.level)"
    $slotLock=Enter-BeWbcCacheSlot -CacheRoot $cacheBase -Key $slotName
    try {
        $slot=Join-Path $cacheBase $slotName
        if ([IO.Directory]::CreateDirectory($slot).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Refusing linked WBC cache' }
        $hit=$false
        $cacheKey=''
        $receipt=''
        if ([IO.File]::Exists("$slot/key.json")) {
            try {
                Assert-LocalModuleFile "$slot/key.json" 4096
                $c=Get-Content -LiteralPath "$slot/key.json" -Raw | ConvertFrom-Json -DateKind String
                if ($c.owner -ceq 'be.wbc-cache/1' -and $c.slot -ceq $slotName -and
                    $c.key -is [string] -and $c.key -cmatch '\A[0-9a-f]{64}\z') {
                    Assert-LocalModuleFile "$slot/gameplay.wanglib" 16MB
                    Assert-LocalModuleFile "$slot/gameplay.pack.json" 1MB
                    [IO.File]::Copy("$slot/gameplay.wanglib",$image)
                    [IO.File]::Copy("$slot/gameplay.pack.json","$payload/gameplay.pack.json")
                    if ($c.image -ceq (Get-BeSha256File $image) -and $c.pack -ceq (Get-BeSha256File "$payload/gameplay.pack.json")) {
                        $probe=Invoke-ModuleTool (@('probe')+$keyArgs+@($c.key,$payload,[string]$identity.build)) | ConvertFrom-Json
                        if ($probe.hit -isnot [bool] -or $probe.hit -ne ($probe.key -ceq $c.key)) {
                            throw 'Inconsistent WBC cache probe'
                        }
                        if ($probe.hit) {
                            Assert-ModuleSet $payload
                            $receipt=[IO.File]::ReadAllText("$payload/modules.json").Trim()
                            $hit=$true
                        }
                        $cacheKey=$probe.key
                    }
                }
            } catch { Write-Verbose "Ignoring invalid WBC cache entry: $_" }
        }
        # An absent/damaged pair still requires a complete import audit and
        # source key. If a probe failed, this also propagates invalid graphs.
        if (!$cacheKey) { $cacheKey=(Invoke-ModuleTool (@('key')+$keyArgs)|ConvertFrom-Json).key }
        if ($cacheKey -cnotmatch '\A[0-9a-f]{64}\z') { throw 'Invalid gameplay archive key' }
        if (!$hit) {
            [IO.File]::Delete($image)
            [IO.File]::Delete("$payload/gameplay.pack.json")
            if ($PlayerEntry -and $Platform -in 'windows','linux','macos') {
                Invoke-BeProcess $wang @('check',"$lib/src/BeGameModules_$Platform.wang",'--strip-editor') 120 -SlotWaitSeconds 20 |
                    ForEach-Object { Write-Verbose $_ }
            }
            Invoke-ArchiveCompiler $lib $image $Target -Player
            $receipt=Invoke-ModuleTool (@('manifest')+$inputs+@($graph,$payload,[string]$identity.build))
            Assert-ModuleSet $payload
            $cache=@{owner='be.wbc-cache/1';slot=$slotName;key=$cacheKey;image=(Get-BeSha256File $image);pack=(Get-BeSha256File "$payload/gameplay.pack.json")}
            [IO.File]::WriteAllText("$temp/key.json",($cache|ConvertTo-Json -Compress))
            Publish-ModuleData $image "$slot/gameplay.wanglib"
            Publish-ModuleData "$payload/gameplay.pack.json" "$slot/gameplay.pack.json"
            Publish-ModuleData "$temp/key.json" "$slot/key.json"
        }
        [IO.Directory]::SetLastWriteTimeUtc($slot,[DateTime]::UtcNow)
    } finally { $slotLock.Dispose() }
    try { Invoke-BeWbcCachePrune -CacheRoot $cacheBase -KeepKey $slotName }
    catch { Write-Verbose "WBC prune deferred: $_" }
    if ($CacheStatus) { $CacheStatus.Value=$hit }
    Write-Verbose "WBC cache hit=$hit key=$cacheKey"
    Assert-ModuleSet $payload
    if ($PlayerEntry -and $libraries.Count) {
        # The compiler may ignore a declared dependency after its only
        # importer is stripped. Do not forward an unused tree to the Player.
        $compiled=($receipt | ConvertFrom-Json -DateKind String).compiled
        foreach ($item in $libraries) {
            $folder=[IO.Path]::GetFileName($item.source)
            if (!($compiled -clike "vendor/$folder/src/*")) { continue }
            [void][IO.Directory]::CreateDirectory("$stage/vendor")
            Copy-Item -LiteralPath "$lib/vendor/$folder" -Destination "$stage/vendor/$folder" -Recurse
            if ($item.state -ceq 'indirect') { continue }
            $line=$item.alias+' = { path = "vendor/'+$folder+'" }'
            Add-Content -LiteralPath "$stage/wang.toml" -Value $line -Encoding utf8NoBOM
        }
    }
    if ($PlayerEntry -and $plan.managed) {
        $name="BeGameModules_$Platform.wang"
        [IO.File]::Copy("$lib/src/$name","$stage/src/$name",$false)
        $import='import "'+$name+'" as be_game_modules;'+[char]10
        [IO.File]::WriteAllText($playerFile.FullName,$import+[IO.File]::ReadAllText($playerFile.FullName))
    }
    if ([IO.Path]::Exists($Out)) {
        Assert-ModuleSet $Out
        $existing=Invoke-ModuleTool @('verify',$Out,(Get-ModuleWebDigest $Out))
        if ($receipt -cne $existing) { throw 'Choose a new module output directory. The existing build is unchanged.' }
    } else {
        $parent=[IO.Path]::GetDirectoryName($Out)
        [void][IO.Directory]::CreateDirectory($parent)
        $publish=Join-Path $parent ('.be-modules-'+[guid]::NewGuid().ToString('N'))
        [void][IO.Directory]::CreateDirectory($publish)
        try {
            Copy-ModuleSet $payload $publish
            [IO.Directory]::Move($publish,$Out)
        } finally {
            if ([IO.Directory]::Exists($publish)) {
                foreach ($leaf in 'gameplay.wanglib','gameplay.pack.json','modules.json') { [IO.File]::Delete("$publish/$leaf") }
                [IO.Directory]::Delete($publish)
            }
        }
    }
    if ($BuildTimings) { $BuildTimings.Value=$timings }
    return $receipt
} finally { Close-BeRunCache $lease }
