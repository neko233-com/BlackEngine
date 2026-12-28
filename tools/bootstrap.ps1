#requires -Version 7.7
# Installer host. Prepare and Verify do not invoke Wang, Git, or a package script.
[CmdletBinding()]
param(
    [ValidateSet('Stage','Prepare','Verify')][string]$Action='Prepare',
    [string]$Root,[string]$Bundle,[string]$Mirror,[switch]$Offline,[string]$Wang,
    [string]$EditorExe,[string]$EditorSha256,[string]$Probe,[string]$ProbeSha256,
    [Collections.IDictionary]$Apps,[switch]$SplitCompiler,
    [ValidateRange(1,4)][int]$Jobs=2
)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/resolve-gui.ps1"
. "$PSScriptRoot/bootstrap/runtime.ps1"
. "$PSScriptRoot/bootstrap/apps.ps1"
$editor=[IO.Path]::GetFullPath("$PSScriptRoot/../editor")
$target=Get-BeBootstrapTarget

function New-BeRuntimeStage {
    if (!$Root -or !$Wang -or $Bundle -or $Mirror -or $Offline) { throw 'Stage requires -Root NEW_DIRECTORY -Wang TRUSTED_NATIVE_EXE' }
    $dest=[IO.Path]::GetFullPath($Root)
    Assert-BeRuntimePath $dest
    if ([IO.Path]::Exists($dest)) { throw 'Stage requires a fresh destination' }
    $exe=(Get-Item -LiteralPath $Wang).FullName
    Assert-BeRuntimePath $exe
    Assert-BeNativeTarget $exe
    $chosen=[ordered]@{}
    if ($Apps) { foreach ($name in $Apps.Keys) { $chosen.Add($name,$Apps[$name]) } }
    if ($EditorExe -or $EditorSha256) { $chosen.Add('editor',@{path=$EditorExe;sha256=$EditorSha256}) }
    if ($Probe -or $ProbeSha256) { $chosen.Add('probe',@{path=$Probe;sha256=$ProbeSha256}) }
    $inputs=Read-BeAppInputs $chosen
    $pin=Read-BeGuiPin ([IO.File]::ReadAllText("$editor/wang.toml")) ([IO.File]::ReadAllText("$editor/wang.lock"))
    $gui=Get-BeGuiRoot -Editor $editor
    if (![IO.Directory]::Exists("$gui/.git")) { throw 'Release staging requires the original locked GUI Git checkout' }
    $guiTree=Get-BeGuiTreeHash $gui -Source -SourcesOnly:$SplitCompiler
    $version=[regex]::Match([IO.File]::ReadAllText("$PSScriptRoot/../wang.toml"),'(?m)^version\s*=\s*"([^"]+)"\s*$').Groups[1].Value
    $meta=[ordered]@{
        schema='be.desktop/1';target=$target;release=$version
        wang=[ordered]@{file=Get-BeRuntimeAsset 'wang' $target $pin}
        gui=[ordered]@{file=Get-BeRuntimeAsset 'gui' $target $pin;git=$pin.Git;tag=$pin.Tag;commit=$pin.Commit;tree=$guiTree}
    }
    if ($SplitCompiler) {
        $release=Get-Content "$editor/wang-release.json" -Raw | ConvertFrom-Json -AsHashtable
        $meta.wang.delivery='release'
        $meta.wang.version=$release.version
        $meta.wang.bytes=([IO.FileInfo]$exe).Length
        $meta.wang.sha256=$release.assets[$target].compilerSha256
    }
    $stage="$dest.partial-$([guid]::NewGuid().ToString('N'))"
    $null=[IO.Directory]::CreateDirectory($stage)
    try {
        if ($inputs.Count) {
            $meta.apps=[ordered]@{}
            $null=[IO.Directory]::CreateDirectory("$stage/bin")
            foreach ($name in ($inputs.Keys | Sort-Object -CaseSensitive)) {
                $item=$inputs[$name]
                $meta.apps[$name]=$item.asset
                $copy=Join-Path $stage 'bin' $item.asset.file
                [IO.File]::Copy($item.path,$copy)
                Assert-BeRuntimeAsset $copy $item.asset
                if (!$IsWindows) { [IO.File]::SetUnixFileMode($copy,[IO.UnixFileMode]'UserRead,UserExecute,GroupRead,GroupExecute,OtherRead,OtherExecute') }
            }
        }
        if (!$SplitCompiler) { [IO.File]::Copy($exe,"$stage/$($meta.wang.file)") }
        $compression=if ($SplitCompiler) { [IO.Compression.CompressionLevel]::SmallestSize } else { [IO.Compression.CompressionLevel]::Fastest }
        $archive=[IO.Compression.ZipFile]::Open("$stage/$($meta.gui.file)",'Create')
        try {
            foreach ($name in Get-BeGuiRuntimeFiles $gui -Source -SourcesOnly:$SplitCompiler) {
                $entry=$archive.CreateEntry($name,$compression)
                $entry.LastWriteTime=[DateTimeOffset]::new(2000,1,1,0,0,0,[TimeSpan]::Zero)
                $out=$entry.Open()
                try {
                    $source=[IO.File]::OpenRead("$gui/$name")
                    try { $source.CopyTo($out) } finally { $source.Dispose() }
                } finally { $out.Dispose() }
            }
        } finally { $archive.Dispose() }
        foreach ($asset in $meta.wang,$meta.gui) {
            if ($asset.Contains("delivery")) {continue}
            $asset.bytes=([IO.FileInfo]"$stage/$($asset.file)").Length
            $asset.sha256=Get-BeRuntimeHash "$stage/$($asset.file)"
        }
        if ((Get-BeRuntimeHash $exe) -cne $meta.wang.sha256 -or (Get-BeGuiTreeHash $gui -Source -SourcesOnly:$SplitCompiler) -cne $guiTree) {
            throw 'Release input changed while staging'
        }
        [IO.File]::WriteAllText("$stage/runtime.json",($meta | ConvertTo-Json -Depth 4 -Compress))
        $null=Read-BeRuntimeLock $stage $editor
        [IO.Directory]::Move($stage,$dest)
    } finally { if ([IO.Directory]::Exists($stage)) { [IO.Directory]::Delete($stage,$true) } }
    [ordered]@{ok=$true;target=$target;bundled=$dest;manifest=Join-Path $dest 'runtime.json'}
}

function Get-BeRuntimeMirror([string]$Location) {
    if (!$Location) { return $null }
    if ([IO.Path]::IsPathFullyQualified($Location) -and $Location -notmatch '^[\\/]{2}') {
        Assert-BeRuntimePath $Location
        if (![IO.Directory]::Exists($Location)) { throw 'Missing local mirror directory' }
        return [IO.Path]::GetFullPath($Location)
    }
    $uri=$null
    if (![Uri]::TryCreate($Location,[UriKind]::Absolute,[ref]$uri) -or $uri.Scheme -ne 'https' -or
        !$uri.Host -or $uri.UserInfo -or $uri.Query -or $uri.Fragment -or $Location -match '[\s\\]') {
        throw 'Mirror must be an absolute local directory or an HTTPS base without credentials, query or fragment'
    }
    [Uri]($uri.AbsoluteUri.TrimEnd('/')+'/')
}

function Expand-BeGuiRuntime([string]$Zip,[string]$Path) {
    $archive=[IO.Compression.ZipFile]::OpenRead($Zip)
    try {
        $total=0L
        if ($archive.Entries.Count -gt 512) { throw 'Too many GUI files' }
        foreach ($entry in $archive.Entries) {
            $name=$entry.FullName
            $total+=$entry.Length
            if ($total -gt 128MB -or !(Test-BeGuiRuntimeFile $name)) { throw "Unsupported GUI archive entry: $name" }
            $out=Join-Path $Path $name
            $null=[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($out))
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry,$out,$false)
        }
    } finally { $archive.Dispose() }
    if ((Get-BeGuiTreeHash $Path -SourcesOnly:$split) -cne $lock.gui.tree) { throw 'Extracted GUI tree hash mismatch' }
}

function Get-BeRuntimeResult([string]$Runtime,[string]$Source) {
    $homePath=Join-Path $Runtime 'wang-home'
    $exe=if ($split) { $cli.wangExe } else { Join-Path $Runtime $exeName }
    $gui=Join-Path $Runtime 'wang-gui'
    [ordered]@{ok=$true;target=$target;root=$Root;bundled=$Bundle;runtime=$Runtime;wangExe=$exe;wangHome=$homePath;guiRoot=$gui;source=$Source;cacheHit=($Source -eq 'cache');assets=@()}
}

function Read-BeRuntimeCache {
    Assert-BeRuntimePath $pointer
    if (![IO.File]::Exists($pointer)) { return $null }
    if (([IO.FileInfo]$pointer).Length -ne 32) { throw 'Invalid runtime cache pointer' }
    $id=[IO.File]::ReadAllText($pointer)
    if ($id -cnotmatch '\A[0-9a-f]{32}\z') { throw 'Invalid runtime cache pointer' }
    $result=Get-BeRuntimeResult (Join-Path $Root "be-runtime-$($lock.digest)-$id") 'cache'
    Assert-BeRuntimeAsset $result.wangExe $lock.wang
    Assert-BeNativeTarget $result.wangExe
    if (!$IsWindows -and !([IO.File]::GetUnixFileMode($result.wangExe) -band [IO.UnixFileMode]::UserExecute)) { throw 'Compiler is not executable' }
    Assert-BeRuntimePath $result.wangHome
    if (![IO.Directory]::Exists($result.wangHome)) { throw 'Missing Wang home' }
    if ((Get-BeBundledGuiRoot -Editor $editor -WangHome $result.wangHome -Bundle $Bundle) -cne $result.guiRoot) { throw 'Missing verified GUI tree' }
    $result
}

function Install-BeRuntime {
    $id=[guid]::NewGuid().ToString('N')
    $stage=Join-Path $Root "incoming-$id"
    $pending="$pointer.$id"
    $null=[IO.Directory]::CreateDirectory($stage)
    try {
        $zip=Join-Path $stage 'gui.zip'
        $exe=Join-Path $stage $exeName
        if ($split) {
            # The GUI sources are an immutable part of BE. A missing file is
            # an incomplete installation, never a request to fetch wang-gui.
            Assert-BeRuntimeAsset "$Bundle/$($lock.gui.file)" $lock.gui
            $zip="$Bundle/$($lock.gui.file)"
            $exe=$cli.wangExe
            $source=if ($cli.cacheHit) { 'compiler-cache' } else { $cli.source }
            $guiSource='bundled'
            $batch=@(@{file=$lock.gui.file;source=$guiSource},@{file=$lock.wang.file;source=$cli.source})
        } else {
            $batch=@(Copy-BeRuntimeBatch -Lock $lock -Bundle $Bundle -Mirror $selectedMirror -Offline:$Offline -Jobs $Jobs -Zip $zip -Exe $exe)
            $guiSource=$batch[0].source
            $source=$batch[1].source
        }
        Expand-BeGuiRuntime $zip (Join-Path $stage 'wang-gui')
        if (!$split) { [IO.File]::Delete($zip) }
        Assert-BeNativeTarget $exe
        if (!$split -and !$IsWindows) { [IO.File]::SetUnixFileMode($exe,[IO.UnixFileMode]'UserRead,UserWrite,UserExecute') }
        $null=[IO.Directory]::CreateDirectory("$stage/wang-home")
        if ($source -eq 'bundled') { $source=$guiSource }
        $runtime=Join-Path $Root "be-runtime-$($lock.digest)-$id"
        [IO.File]::WriteAllText($pending,$id)
        [IO.Directory]::Move($stage,$runtime)
        try {
            [IO.File]::Move($pending,$pointer,$true)
        } catch {
            # Rename only our unpublished generation back to private staging.
            # The per-digest lease still excludes other publishers here. A
            # failed directory move above never enters this rollback path.
            [IO.Directory]::Move($runtime,$stage)
            throw
        }
        $result=Get-BeRuntimeResult $runtime $source
        $result.assets=$batch
        $result
    } finally {
        if ([IO.Directory]::Exists($stage)) { [IO.Directory]::Delete($stage,$true) }
        if ([IO.File]::Exists($pending)) { [IO.File]::Delete($pending) }
    }
}

if ($Action -eq 'Stage') { New-BeRuntimeStage | ConvertTo-Json -Compress; return }
if ($SplitCompiler -or $Wang -or $Apps -or $EditorExe -or $EditorSha256 -or $Probe -or $ProbeSha256) { throw 'Executable inputs are only accepted for Stage' }
$Bundle=Get-BeRuntimeBundle $Bundle
$lock=Read-BeRuntimeLock $Bundle $editor
$verified=[ordered]@{}
if ($lock.Contains('apps')) {
    if ($lock.apps -isnot [Collections.IDictionary]) { throw 'Invalid bootstrap app inventory' }
    foreach ($name in $lock.apps.Keys) { $verified[$name]=Read-BeRuntimeApp $Bundle $lock $name }
}
$selectedMirror=Get-BeRuntimeMirror $Mirror
if (!$Root) {
    $private=[Environment]::GetFolderPath('LocalApplicationData','DoNotVerify')
    if (!$private) { throw 'No per-user data directory. Supply -Root DIRECTORY.' }
    $Root=Join-Path $private 'BlackEngine/toolchains'
}
$Root=[IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetFullPath($Root))
Assert-BeRuntimePath $Root
$split=$lock.wang.Contains('delivery')
if ($split) {
    Assert-BeRuntimeAsset "$Bundle/$($lock.gui.file)" $lock.gui
    $actionName=if ($Action -eq 'Verify') { 'Verify' } else { 'Download' }
    $cli=& "$PSScriptRoot/wang-compiler.ps1" -Action $actionName -Root $Root -Mirror $Mirror -Offline:$Offline | ConvertFrom-Json
    Assert-BeRuntimeAsset $cli.wangExe $lock.wang
}
$pointer=Join-Path $Root "$($lock.digest).current"
$exeName=if ($IsWindows) { 'wang.exe' } else { 'wang' }
if ($Action -eq 'Verify') {
    $result=Read-BeRuntimeCache
    if (!$result) { throw 'Bootstrap unavailable. Run Prepare first.' }
} else {
    $null=[IO.Directory]::CreateDirectory($Root)
    $guard=Join-Path $Root "$($lock.digest).lock"
    Assert-BeRuntimePath $guard
    Assert-BeRuntimePath $pointer
    # Independent platform builds may need the same installed compiler.
    # Serialize cache preparation without holding a lease during the build.
    $timer=[Diagnostics.Stopwatch]::StartNew()
    while($true){
        try{$lease=[IO.File]::Open($guard,'OpenOrCreate','ReadWrite','None');break}
        catch [IO.IOException]{
            if($timer.Elapsed.TotalSeconds -ge 30 -or ![IO.File]::Exists($guard)){throw}
            Start-Sleep -Milliseconds 100
        }
    }
    try {
        try { $result=Read-BeRuntimeCache } catch { Write-Verbose $_.Exception.Message; $result=$null }
        if (!$result) { $result=Install-BeRuntime }
    } finally { $lease.Dispose() }
}
$result.apps=$verified
$result | ConvertTo-Json -Depth 4 -Compress
