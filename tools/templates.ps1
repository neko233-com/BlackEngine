#requires -Version 7.5
# Catalog, Hub and agent CLI share one implementation. No execution on List/Create.
[CmdletBinding()]
param(
    [ValidateSet('List','Profiles','Create','Info','Check','Test','Replay','Build','Play','Verify')][string]$Action='List',
    [ValidateSet('demo2d','demo3d')][string]$Id,
    [ValidateSet('2d','3d','hd2d')][string]$RenderPreset,
    [string]$Project,
    [string]$ApplicationId,
    [switch]$ReportPlayer,
    [switch]$CachedDemo,
    [ValidateSet('behavior','models','gameplay')][string]$ScenePreset='behavior',
    [ValidateSet('d3d12')][string]$GraphicsBackend='d3d12',
    [ValidateSet('default','disabled','low','medium','high')][string]$StripLevel='default'
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
if ($Action -ne 'Create' -and $PSBoundParameters.ContainsKey('ScenePreset')) { throw 'ScenePreset is only valid for Create' }
if ($ReportPlayer -and $Action -ne 'Play') { throw 'ReportPlayer requires Play' }
if ($PSBoundParameters.ContainsKey('GraphicsBackend') -and $Action -notin 'Build','Play','Verify') {
    throw 'GraphicsBackend requires a gameplay Build, Play or Verify action'
}
if ($PSBoundParameters.ContainsKey('StripLevel') -and $Action -ne 'Build') {
    throw 'StripLevel requires a gameplay Build action'
}
$ScenePreset=$ScenePreset.ToLowerInvariant()
$identityOptions = @{}
if ($PSBoundParameters.ContainsKey('ApplicationId')) {
    if ($Action -ne 'Create') { throw 'ApplicationId is only valid for Create' }
    $identityOptions.ApplicationId = $ApplicationId
}
$engine = Split-Path $PSScriptRoot
if ($Action -in "Create","Profiles") { . "$engine/templates/render-presets.ps1" }
if ($Action -ne 'Create' -and $RenderPreset) { throw 'RenderPreset requires Create' }
if ($Action -eq 'Profiles') {
    $profiles = @(foreach ($name in '2d','3d','hd2d') { Get-BeRenderPreset $name })
    ConvertTo-Json -InputObject $profiles -Depth 4 -Compress
    return
}
# Only the installed copy has this flag set by the desktop staging script.
# Never infer it from a missing file, a project option or the environment.
$desktopTemplates = $false
$useCache=$desktopTemplates -or $CachedDemo
$catalog = Get-Content -LiteralPath "$engine/templates/catalog.json" -Raw | ConvertFrom-Json -DateKind String
if ($catalog.format -cne 'blackengine.templates/1' -or ($catalog.templates.id -join ',') -cne 'demo2d,demo3d') {
    throw 'Unsupported catalog'
}
# Pin both provenance and the exact file allowlist independently of catalog metadata.
$pins = @{
    demo2d = @{
        revision = 'f60e3906d08d3048f8e6c15f2a6c6b5b81b81edd'
        manifest = '320937F1FB6B21B322153D540BF628C269DF64D09556F5637E4F2732B4BEEC88'
        cachedManifest = '9928FF9CA5FC30C43492190D6574A73DFC4A47B3DC311B314B3F2AD42A6A01F9'
    }
    demo3d = @{
        revision = 'f9b541a406c63b11ec42c9849e5071852d42b26f'
        manifest = '3C06528BA7439F5990393AD691DA6503E65A338ED6F299704C992ACFD2626B58'
        cachedManifest = 'EC7D50591A413FCE362234818B577D985AE9A34CA0C3A326E0820DFCCF9EF6C2'
    }
}
function Read-TemplateBytes([string]$File,[string]$Digest) {
    $item = Get-Item -LiteralPath $File -Force
    if ($item.PSIsContainer -or $item.Length -gt 4MB -or $item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
        throw "Expected a regular template file: $File"
    }
    $bytes = [IO.File]::ReadAllBytes($item.FullName)
    if ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes)) -cne $Digest) {
        throw "Template integrity check failed: $File"
    }
    return ,$bytes
}
function Copy-TemplateSource([string]$Key,[string]$Destination,[string]$DemoRoot) {
    $base = "$DemoRoot/templates/sources"
    $source = "$base/$Key"
    $dirs=@("$DemoRoot/templates",$base,$source,"$source/docs","$source/src")
    if (!$useCache) { $dirs+="$source/tests" }
    foreach ($dir in $dirs) {
        if (![IO.Directory]::Exists($dir) -or [IO.File]::GetAttributes($dir) -band [IO.FileAttributes]::ReparsePoint) {
            throw "Expected a local template directory: $dir"
        }
    }
    # The immutable remote demo revision predates the source syntax migration.
    $digest=if ($useCache) { $pins[$Key].cachedManifest } else { $pins[$Key].manifest }
    $manifest = Read-TemplateBytes "$base/$Key.sha256" $digest
    foreach ($line in [Text.Encoding]::UTF8.GetString($manifest).TrimEnd([char]10).Split([char]10)) {
        if ($line -cnotmatch '\A([A-F0-9]{64})  ((?:src|docs|tests)/[a-zA-Z0-9_-]+\.(?:wang|test\.wang|md)|README\.md|wang\.toml)\z') {
            throw "Unexpected template entry: $line"
        }
        $relative = $Matches[2]
        if ($useCache -and $relative.StartsWith('tests/',[StringComparison]::Ordinal)) { continue }
        $bytes = Read-TemplateBytes "$source/$relative" $Matches[1]
        if ($Destination) {
            $target = "$Destination/$relative"
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($target))
            # Only the verified historical demo archive needs the binding update.
            if ($useCache -and $relative.EndsWith('.wang')) {
                $sourceText=[Text.Encoding]::UTF8.GetString($bytes)
                $bytes=[Text.Encoding]::UTF8.GetBytes($sourceText.Replace(' let ',' const ').Replace("`nlet ","`nconst "))
            }
            [IO.File]::WriteAllBytes($target,$bytes)
        }
    }
}
function Get-Template($row) {
    if ($row.id -cnotin 'demo2d','demo3d' -or $row.source -cne "templates/sources/$($row.id)" -or
        $row.revision -cne $pins[$row.id].revision) { throw 'Invalid template record' }
    $demoRoot=$engine
    if ($useCache) {
        $demoRoot=(& "$engine/tools/demo-source.ps1" -Name $row.id -Action Status).root
    }
    $source = [IO.Path]::GetFullPath($row.source,$demoRoot)
    $preview = "$demoRoot/templates/previews/$($row.id).png"
    $ready = [IO.File]::Exists($preview)
    if ($Action -eq 'List' -and $ready) {
        try { Copy-TemplateSource $row.id -DemoRoot $demoRoot } catch { Write-Verbose $_.Exception.Message; $ready = $false }
    }
    [ordered]@{id=$row.id;name=$row.name;description=$row.description;revision=$row.revision
        source=$source;preview=[IO.Path]::GetFullPath($preview);available=[bool]$ready}
}
function New-TemplateProject($Template,[string]$Path) {
    $demoRoot=$engine
    if ($useCache) { $demoRoot=(& "$engine/tools/demo-source.ps1" -Name $Template.id -Action Require).root }
    if (!$Template.available) { throw "Missing preview for template $($Template.id)" }
    $name = [IO.Path]::GetFileName($Path)
    $parent = [IO.Path]::GetDirectoryName($Path)
    if (!$parent -or ![IO.Directory]::Exists($parent)) { throw 'Choose an existing project parent folder' }
    if (!$name.Trim() -or $name.Length -gt 80 -or $name.IndexOfAny([IO.Path]::GetInvalidFileNameChars()) -ge 0 -or
        $name -match '[. ]$|^(con|prn|aux|nul|com[1-9]|lpt[1-9])(\.|$)') { throw 'Invalid project name' }
    if ([IO.Path]::Exists($Path)) { throw "Destination already exists: $Path" }
    $relative = [IO.Path]::GetRelativePath($engine,$Path).Replace('\','/')
    $testRun = $relative -cmatch '^(\.wang-tmp/be-guard/run-[a-f0-9]{32})/' -and [IO.File]::Exists("$engine/$($Matches[1])/.be-owner")
    if (!$testRun -and ![IO.Path]::IsPathRooted($relative) -and $relative -notlike '../*' -and $relative -notlike 'build/*') {
        throw 'Create projects outside the engine source tree'
    }
    $ancestor = [IO.DirectoryInfo]::new($parent)
    while ($ancestor) {
        if ($ancestor.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Project parent links are not allowed' }
        if ([IO.File]::Exists("$($ancestor.FullName)/blackengine.project.json")) { throw 'Nested projects are not allowed' }
        $ancestor = $ancestor.Parent
    }
    $staging = Join-Path $parent ('.be-create-'+[guid]::NewGuid().ToString('N'))
    $tmp = New-Item -Path $staging -ItemType Directory
    try {
        Copy-TemplateSource $Template.id $staging $demoRoot
        if (![IO.File]::Exists("$staging/src/main.wang")) { throw 'Missing template entry' }
        & "$engine/templates/prepare.ps1" -Stage $staging -Id $Template.id
        # Keep the upstream replay snapshots pinned, adapt only this new project.
        [IO.File]::Copy("$engine/src/core/Logger.wang","$staging/src/Logger.wang")
        $replay=[IO.File]::ReadAllText("$staging/src/main.wang")
        [IO.File]::WriteAllText("$staging/src/main.wang",'import "Logger.wang" as Logger;'+[char]10+$replay.Replace('Io.Println(','Logger.Info('))
        (& "$engine/tools/read-logger-settings.ps1").settings | ConvertTo-Json |
            Set-Content -LiteralPath "$staging/logger.settings.json" -Encoding utf8NoBOM
        $assets = [IO.Directory]::CreateDirectory("$staging/assets").FullName
        foreach ($file in 'player.audio.json','player.texture.json','warm.layers.json','stone.texture.json') {
            [IO.File]::Copy("$demoRoot/assets/$file","$assets/$file")
        }
        $sprites = $ScenePreset -eq 'gameplay' -and $Template.id -eq 'demo2d'
        if ($ScenePreset -eq 'gameplay') {
            $play = if ($sprites) { 'sprites' } else { 'gameplay' }
            $adapter=[IO.File]::ReadAllText("$demoRoot/templates/$play.wang.in")
            if ($useCache) { $adapter=$adapter.Replace(' let ',' const ').Replace("`nlet ","`nconst ") }
            # The pinned remote adapters predate the engine Logger bridge.
            if (!$adapter.Contains('pub fn PlayerLogs(')) {
                $adapter='import "Logger.wang" as Logger;'+[char]10+$adapter
                $adapter=$adapter.Replace('pub fn start(speed: int64) -> Session {',"pub fn start(speed: int64) -> Session {`n    Logger.Debug(`"gameplay.start speed={speed}`");")
                $adapter+=[char]10+'pub fn PlayerLogs(mask: int64) -> string { return Logger.TakeLogs(mask); }'+[char]10
            }
            [IO.File]::WriteAllText("$staging/src/gameplay.wang",$adapter)
            if (!$useCache) { [IO.File]::Copy("$engine/templates/$play.test.wang.in","$staging/tests/gameplay.test.wang") }
        }
        if (!$sprites -and $ScenePreset -in 'models','gameplay') {
            [void][IO.Directory]::CreateDirectory("$assets/models")
            foreach ($modelFile in 'orbit.glb','lunar.glb') {
                [IO.File]::Copy("$demoRoot/assets/models/$modelFile","$assets/models/$modelFile")
            }
        }
        if ($sprites) {
            & "$engine/templates/prepare-hit.ps1" -Stage $staging
            foreach ($file in 'sprites.png','sprites-night.png') { [IO.File]::Copy("$demoRoot/assets/$file","$assets/$file") }
            [IO.File]::Copy("$demoRoot/assets/player.scene.json","$assets/main.scene")
            [IO.File]::Copy("$demoRoot/templates/sprites.graph.json","$assets/game.graph.json")
        } else {
            [IO.File]::Copy("$demoRoot/assets/$ScenePreset.scene.json","$assets/main.scene")
            [IO.File]::Copy("$demoRoot/assets/$ScenePreset-night.scene.json","$assets/night.scene.json")
            $graph = [IO.File]::ReadAllText("$demoRoot/assets/$ScenePreset.graph.json")
            [IO.File]::WriteAllText("$assets/game.graph.json",$graph.Replace("$ScenePreset.scene.json",'main.scene').Replace("$ScenePreset-night.scene.json",'night.scene.json'))
        }
        $preview = if ($ScenePreset -eq 'gameplay') { "$demoRoot/templates/previews/$play.png" } else { $Template.preview }
        [IO.File]::Copy($preview,"$assets/preview.png")
        [IO.File]::Copy("$engine/templates/devices.json","$assets/devices.json")
        [IO.File]::Copy("$engine/assets/branding/app.svg","$assets/icon.svg")
        $guide = if ($desktopTemplates) { 'PROJECT-DESKTOP-AGENTS.md' } else { 'PROJECT-AGENTS.md' }
        [IO.File]::Copy("$engine/templates/$guide","$staging/AGENTS.md")
        [IO.File]::WriteAllLines("$staging/.gitignore",[string[]]@('/build/','/dist/','/target/','/.wang-tmp/','*.exe','*.obj','*.pdb'))
        $projectInfo = [ordered]@{format='blackengine.project/1';name=$name;template=$Template.id;revision=$Template.revision
            entry='src/main.wang';scene='assets/main.scene';graph='assets/game.graph.json';preview='assets/preview.png'}
        if ($ScenePreset -eq 'gameplay') { $projectInfo.gameplay = 'src/gameplay.wang' }
        Install-BeRenderPreset $profile $staging ($ScenePreset -eq 'gameplay') $demoRoot
        $projectInfo.render = $profile
        $projectInfo | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath "$staging/blackengine.project.json" -Encoding utf8NoBOM
        [ordered]@{format='be.game/1';title=$name;palette=0;speed=1;width=1920;height=1080} | ConvertTo-Json |
            Set-Content -LiteralPath "$staging/game.settings.json" -Encoding utf8NoBOM
        $null = & "$engine/tools/player-identity.ps1" -Project $staging -Initialize @identityOptions
        # A just-written child can briefly be held open by Windows. Retry the
        # same atomic move only while the original stage and empty target remain.
        for ($attempt=0; ; $attempt++) {
            try {
                [IO.Directory]::Move($staging,$Path)
                break
            } catch {
                $cause=$_.Exception.GetBaseException()
                if ($attempt -ge 4 -or ($cause.HResult -band 65535) -notin 5,32,33 -or
                    (Test-Path -LiteralPath $Path) -or ![IO.Directory]::Exists($staging)) { throw }
                $current=Get-Item -LiteralPath $staging -Force
                if ($current.FullName -ne $tmp.FullName -or $current.LinkType -or
                    $current.CreationTimeUtc -ne $tmp.CreationTimeUtc) { throw }
                Start-Sleep -Milliseconds (60 * (1 -shl $attempt))
            }
        }
        $projectInfo | ConvertTo-Json -Depth 5 -Compress
    } finally {
        if ([IO.Directory]::Exists($staging)) {
            $actual = Get-Item -LiteralPath $staging -Force
            if ($actual.FullName -eq $tmp.FullName -and $actual.Parent.FullName -eq $parent -and
                $actual.Name -cmatch '^\.be-create-[a-f0-9]{32}$' -and !$actual.LinkType) {
                Remove-Item -LiteralPath $actual.FullName -Recurse -Force
            }
        }
    }
}
if ($Action -eq 'List') {
    $rows = @(foreach ($row in $catalog.templates) { Get-Template $row })
    ConvertTo-Json -InputObject $rows -Compress
    exit 0
}
if ([string]::IsNullOrWhiteSpace($Project)) { throw '-Project is required' }
$path = [IO.Path]::TrimEndingDirectorySeparator($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Project))
if ($Action -eq 'Create') {
    if (!$Id) { throw 'Create requires -Id demo2d or demo3d' }
    if (!$RenderPreset) { $RenderPreset = $Id.Substring(4) }
    $profile = Get-BeRenderPreset $RenderPreset
    if ($profile.source -ne $Id) { throw 'Incompatible render profile and source template' }
    $item = $catalog.templates | Where-Object id -eq $Id
    New-TemplateProject (Get-Template $item) $path
    exit 0
}
$manifest = Get-Item -LiteralPath "$path/blackengine.project.json" -Force
if ($manifest.PSIsContainer -or $manifest.LinkType -or $manifest.Length -gt 16384) { throw 'Invalid project manifest' }
$meta = Get-Content -LiteralPath $manifest.FullName -Raw | ConvertFrom-Json -DateKind String
if ($meta.format -cne 'blackengine.project/1' -or $meta.template -cnotin 'demo2d','demo3d' -or $meta.entry -cne 'src/main.wang') {
    throw 'Expected a BlackEngine game project'
}
$entryPlan = & "$PSScriptRoot/project-graph.ps1" -Project $path
$gameEntry = $null -ne $meta.PSObject.Properties['gameplay']
if ($gameEntry) {
    if ($meta.gameplay -isnot [string] -or $meta.gameplay -cnotin 'src/gameplay.wang','src/GamePlay.wang') {
        throw 'Missing or invalid project gameplay entry; refusing software fallback'
    }
    $gameSource=Get-Item -LiteralPath "$path/src" -Force
    if (!$gameSource.PSIsContainer -or $gameSource.Attributes -band [IO.FileAttributes]::ReparsePoint) {
        throw 'Expected a regular project source directory'
    }
    $leaf=[IO.Path]::GetFileName($meta.gameplay)
    $match=@(Get-ChildItem -LiteralPath $gameSource.FullName -Filter $leaf -Force | Where-Object { $_.Name -ceq $leaf })
    if ($match.Count -ne 1 -or $match[0].PSIsContainer -or $match[0].Attributes -band [IO.FileAttributes]::ReparsePoint) {
        throw 'Missing or invalid project gameplay entry; refusing software fallback'
    }
}
if (!$gameEntry -and $PSBoundParameters.ContainsKey('GraphicsBackend')) {
    throw 'GraphicsBackend requires a GPU gameplay project, not a software demo'
}
$moduleOptions = @{}
if ($PSBoundParameters.ContainsKey('StripLevel')) {
    if (!$gameEntry -or !$meta.PSObject.Properties['gameplay']) { throw 'StripLevel requires a GPU gameplay project' }
    $moduleOptions.StripLevel = $StripLevel
}
if ($Action -eq 'Info') {
    $identity = & "$PSScriptRoot/player-identity.ps1" -Project $path
    $settings = & "$PSScriptRoot/read-game-settings.ps1" -Project $path
    $group = if ($settings.palette -eq 1) { 'night' } else { '' }
    $plan = if ($group) { & "$PSScriptRoot/project-graph.ps1" -Project $path -AssetGroup $group } else { $entryPlan }
    $mode = if (!$gameEntry) { 'software' } elseif ($meta.template -ceq 'demo2d') { 'sprites' } else { 'actors' }
    $assets = [ordered]@{}
    foreach ($key in 'rgb','scene','texture','audio') {
        if ($plan.Slots[$plan.Group][$key]) { $assets[$key] = $plan.Slots[$plan.Group][$key] }
    }
    [ordered]@{format='be.project-info/1';scene=[IO.Path]::GetRelativePath($path,$entryPlan.MainScene).Replace('\','/');template=$meta.template;presentation=$mode;player=$identity
        resolution=@($settings.width,$settings.height);speed=$settings.speed;palette=$settings.palette;group=$plan.Group
        render=if ($meta.PSObject.Properties['render']) { $meta.render } else { $null }
        assets=$assets;output=if ($gameEntry) { "dist/projects/$($identity.applicationId)" } else { $null }
    } | ConvertTo-Json -Depth 4 -Compress
    return
}
# The installed package omits test fixtures and may omit player tooling.
# Diagnose that boundary before preparing Wang or creating project outputs.
if ($desktopTemplates -and $Action -ne 'Check') {
    $missing = "Desktop template $Action unavailable. Use -Action Check for source validation."
    if ($Action -in 'Replay','Test') {
        if ($Action -eq 'Test' -and (![IO.Directory]::Exists("$path/tests") -or
            !(Get-ChildItem -LiteralPath "$path/tests" -Filter '*.test.wang' -File -Recurse | Select-Object -First 1))) {
            throw "$missing Desktop projects omit tests. Test requires the matching source checkout and its fixtures."
        }
        if (![IO.File]::Exists("$PSScriptRoot/check-replay.mjs") -or ![IO.File]::Exists("$PSScriptRoot/texture-import.mjs") -or
            !(Get-Command node -CommandType Application -ErrorAction SilentlyContinue)) {
            throw "$missing Replay requires the replay checker and Node.js."
        }
    } else {
        $required = if ($gameEntry) {
            'windows/preview.ps1','windows/preview-backend.ps1','player.ps1','windows/build.ps1','windows/check-profiles.ps1'
        } else {
            'demo-player/build.ps1',"demo-player/$($meta.template).wang.in",'demo-player/emit.ps1','demo-player/entry.ps1','cook-scene.ps1'
            if ($Action -eq 'Verify') { 'demo-player/probe.ps1' }
        }
        if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') {
            throw "$missing Player authoring requires Windows x64 Full."
        }
        foreach ($file in $required + 'windows/msvc.ps1') {
            if (![IO.File]::Exists("$PSScriptRoot/$file")) { throw "$missing Windows x64 Full requires tools/$file." }
        }
        if (!$gameEntry) {
            $runtime = if ($env:WANG_AOT_SRC) { [IO.Path]::GetFullPath($env:WANG_AOT_SRC,$path) }
                       else { [IO.Path]::GetFullPath("$PSScriptRoot/../../wang/crates/wang-aot/src") }
            foreach ($file in 'runtime.c','runtime_types.c','sync_runtime.c','log_runtime.c') {
                if (![IO.File]::Exists("$runtime/$file")) { throw "$missing Software player requires matching Wang AOT sources ($file). Set WANG_AOT_SRC." }
            }
        }
    }
}
. "$PSScriptRoot/wang.ps1"
$wang = Get-Wang
Push-Location -LiteralPath $path
try {
    function Invoke-Wang([string[]]$Arguments) {
        Invoke-BeProcess $wang $Arguments 600 | ForEach-Object {
            if ($_ -match '^native: .*\b[1-9]\d* unsupported\b') { throw "Incomplete native suite: $_" }
            $_
        }
    }
    if ($Action -eq 'Check') {
        if ($gameEntry) { $null = & "$engine/tools/player-identity.ps1" -Project $path }
        Invoke-Wang @('check','src/main.wang')
        if ($gameEntry) { Invoke-Wang @('check',$meta.gameplay) }
        return
    }
    foreach ($dir in 'build','build/player','build/replay','build/shots') {
        if ([IO.Path]::Exists("$path/$dir") -and ([IO.File]::GetAttributes("$path/$dir") -band [IO.FileAttributes]::ReparsePoint)) {
            throw 'Refusing a linked build directory'
        }
    }
    if ($Action -in 'Replay','Test') {
        [void][IO.Directory]::CreateDirectory("$path/build/shots")
        # Demo3D's tests read pre-existing frames. Produce fresh ones in an
        # isolated working directory, never use files tracked in the demo.
        $work = New-BeRunCache
        try {
            $dest = [IO.Directory]::CreateDirectory("$($work.FullName)/replay").FullName
            Invoke-BeBuildBin -Wang $wang -Entry 'src/main.wang' -OutDir $dest -Root $path -ExtraArgs @('--backend','native','--no-plugins')
            $exe = @(if ($IsWindows) { Get-ChildItem -LiteralPath $dest -Filter '*.exe' -File } else {
                Get-ChildItem -LiteralPath $dest -File | Where-Object { $_.Extension -eq '' }
            })
            if ($exe.Count -ne 1) { throw "Expected one native replay executable, found $($exe.Count)" }
            [void][IO.Directory]::CreateDirectory("$dest/build/shots")
            Push-Location -LiteralPath $dest
            try {
                Invoke-BeProcess $exe[0].FullName @() 600
            } finally { Pop-Location }
            $shots = foreach ($tag in 'start','mid','end') { "$($meta.template)-$tag.png" }
            & node "$PSScriptRoot/check-replay.mjs" "$dest/build/shots" $meta.template
            if ($LASTEXITCODE) { throw 'Replay frames failed validation' }
            foreach ($shot in $shots) {
                [IO.File]::Move("$dest/build/shots/$shot","$path/build/shots/$shot",$true)
            }
        } finally {
            Close-BeRunCache $work
        }
        if ($Action -eq 'Test') {
            Invoke-Wang @('test','tests','-j','1')
            Invoke-Wang @('test','tests','-j','1','--native')
        }
        return
    }
    if ($gameEntry) {
        & "$PSScriptRoot/windows/preview.ps1" -Project $path -GraphicsBackend $GraphicsBackend -NoLaunch:($Action -ne 'Play') -ReportPlayer:$ReportPlayer @moduleOptions
        return
    }
    $game = "$path/build/player/Game.exe"
    [void][IO.Directory]::CreateDirectory("$path/build/player")
    & "$PSScriptRoot/demo-player/build.ps1" -Project $path -Id $meta.template -OutFile $game -Verify:($Action -eq 'Verify')
    if (![IO.File]::Exists($game)) { throw 'Game build failed' }
    if ($Action -eq 'Play') {
        Invoke-BeProcess $game @() 28800 -ReportPlayer:$ReportPlayer
    }
} finally { Pop-Location }
