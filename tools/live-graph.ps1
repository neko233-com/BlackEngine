#requires -Version 7.5
# Local-only signed graph preview. One key, cache and feed per editor session.
using namespace System.Security.Cryptography
param(
    [string]$Graph = "$PSScriptRoot/../assets/player.graph.json",
    [string]$Project,
    [string]$AssetGroup,
    [string]$CookCache = "$PSScriptRoot/../build/graph-cache",
    [switch]$Launch,
    [switch]$WatchCode,
    [switch]$EditorPlay,
    [switch]$ReportPlayer,
    [string]$Player,
    [guid]$Session = [guid]::NewGuid(),
    [ValidateRange(0,2147483647)][int]$MaxCommits = 0,
    [ValidateSet('wgl','d3d12')][string]$GraphicsBackend='d3d12'
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
if ($PSBoundParameters.ContainsKey('GraphicsBackend') -and (!$Project -or !$Launch -or $Player)) {
    throw 'GraphicsBackend requires -Project -Launch with a newly built player'
}
$GraphicsBackend=$GraphicsBackend.ToLowerInvariant()
if ($EditorPlay -and (!$WatchCode -or !$Launch -or !$Project -or $Player -or !$IsWindows)) {
    throw 'EditorPlay requires -Launch -WatchCode -Project on Windows, never a supplied player'
}
if ($WatchCode -and (!$Launch -or !$Project -or $Player -or !$IsWindows)) {
    throw 'WatchCode requires -Launch -Project on Windows, never a supplied player'
}
$code=$null
if ($Launch -and (!$IsWindows -or $MaxCommits)) { throw 'Launch requires Windows and interactive watch mode' }
$sprites = $false
$signing = @{}
if ($PSBoundParameters.ContainsKey('Project')) {
    if (!$Project -or $PSBoundParameters.ContainsKey('Graph') -or $PSBoundParameters.ContainsKey('Player')) {
        throw 'Project requires a game directory and cannot be combined with Graph or Player'
    }
    $Project = (Get-Item -LiteralPath $Project).FullName
    $signing.ApplicationId = (& "$PSScriptRoot/player-identity.ps1" -Project $Project -RequireGraph).applicationId
    $Graph = "$Project/assets/game.graph.json"
    $meta = Get-Content -LiteralPath "$Project/blackengine.project.json" -Raw | ConvertFrom-Json -AsHashtable
    $sprites = $meta['template'] -ceq 'demo2d' -and $meta['gameplay'] -cin @('src/gameplay.wang','src/GamePlay.wang')
    $particlePath=[IO.Path]::GetFullPath("$Project/assets/particles.json")
    $initialFx=& "$PSScriptRoot/read-particle-settings.ps1" -Project $Project -Sprites:$sprites
    $signing.Particles=[bool]($initialFx -and $initialFx.enabled)
}
if ($AssetGroup -and $AssetGroup -cnotmatch '\A[a-z][a-z0-9_-]{0,31}\z') { throw 'Invalid preview group' }
$source = (Get-Item -LiteralPath $Graph).FullName
$root = [IO.Directory]::CreateDirectory("$PSScriptRoot/../build/graph-preview").FullName
$profile = Join-Path $root $Session.ToString('N')
# Never re-use a session. New-Item without -Force also protects a concurrent start.
$null = New-Item -Path $profile -ItemType Directory
$cache = "$profile/BlackEngine/Player"
$feed = "$profile/feed"
$key = [ECDsa]::Create([ECCurve+NamedCurves]::nistP256)
$client = $null
$watch = $null
$inputs = $null
function Sources-Changed {
    if (!$inputs) { return $true }
    if ($Project -and !$inputs.ContainsKey($particlePath) -and [IO.Path]::Exists($particlePath)) { return $true }
    foreach ($kv in $inputs.GetEnumerator()) {
        $file = [IO.FileInfo]::new($kv.Key)
        if (!$file.Exists -or $file.Attributes -band [IO.FileAttributes]::ReparsePoint -or $file.Length -gt 33554432 -or
            (Get-FileHash -LiteralPath $file.FullName).Hash -ne $kv.Value) { return $true }
    }
    return $false
}
try {
    if ($Launch -and !$Player) {
        # Default Live watches signed data only. Code is a separate local opt-in.
        $Player = "$profile/native/LivePlayer.exe"
        if ($Project) {
            "graphics=$GraphicsBackend"
            # The artist may save again during compilation. Only trust the
            # capability of the generated AOT unit, not the pre-build draft.
            $capability=$null
            & "$PSScriptRoot/player.ps1" windows -Project $Project -AssetGroup $AssetGroup -OutDir "$profile/native" -PreviewOnly -WatchCode:$WatchCode -EditorPlay:$EditorPlay -GraphicsBackend $GraphicsBackend |
                ForEach-Object {
                    if ($_ -is [string] -and $_ -cmatch '^live-emitter=([01])$') { $capability=$Matches[1] }
                    $_
                }
            if ($null -eq $capability) { throw 'Missing Live player particle capability' }
            $signing.Particles=$capability -ceq '1'
        } else {
            & "$PSScriptRoot/windows/build.ps1" -OutDir "$profile/native" -PreviewOnly
        }
        if ($LASTEXITCODE -or ![IO.File]::Exists($Player)) { throw 'Live player build failed' }
        if ($Project) {
            . "$PSScriptRoot/windows/preview-backend.ps1"
            $stream=[IO.File]::OpenRead($Player)
            try { Assert-PreviewBackend -Stream $stream -GraphicsBackend $GraphicsBackend }
            finally { $stream.Dispose() }
        }
        if ($WatchCode) {
            . "$PSScriptRoot/watch-game-code.ps1"
            $code=New-CodeWatch $Project "$profile/native"
        }
    }
    [IO.File]::WriteAllBytes("$profile/public.der",$key.ExportSubjectPublicKeyInfo())
    $watchRoot = if ($Project) { $Project } else { [IO.Path]::GetDirectoryName($source) }
    $watch = [IO.FileSystemWatcher]::new($watchRoot)
    $watch.IncludeSubdirectories = $true
    $watch.NotifyFilter = 'LastWrite, FileName, DirectoryName, Size'
    $watch.InternalBufferSize = 32768
    $version = 0
    $dirty = $true
    $failed = $false
    $audit = [Diagnostics.Stopwatch]::StartNew()
    "profile=$profile"
    do {
        if ($dirty) {
            $dirty = $false
            try {
                $timer = [Diagnostics.Stopwatch]::StartNew()
                $argsPublish = @{
                    Signer=$key; OutDir=$feed; Version=($version+1)
                    SkipUnchanged=$true; Inputs=([ref]$inputs); CookCache=$CookCache
                }
                if ($Project) {
                    $identity = & "$PSScriptRoot/player-identity.ps1" -Project $Project -RequireGraph
                    if ($identity.applicationId -cne $signing.ApplicationId) { throw 'Live applicationId changed; start a new session' }
                    $argsPublish.Project = $Project
                } else { $argsPublish.Graph = $source }
                $published = @(& "$PSScriptRoot/publish-bundle.ps1" @argsPublish)
                $published
                if ($published[-1] -clike 'Published *') { $version++ }
                if ($published[-1] -clike 'Published *' -or $failed) {
                    & "$PSScriptRoot/update-bundle.ps1" -PublicKey "$profile/public.der" -Cache $cache -SourceDir $feed -AssetGroup $AssetGroup -Sprites:$sprites @signing
                    $details = ''
                    if ($Project) {
                        # Report the committed catalog, never re-read a possibly newer draft.
                        $saved = [IO.File]::OpenText("$cache/bundle/accepted.be4")
                        try {
                            $binding = $saved.ReadLine()
                            $head = $saved.ReadLine()
                            $settings = $saved.ReadLine().Split(':')
                        } finally { $saved.Dispose() }
                        if ($binding -cne "BPG1:$AssetGroup" -or !$head.StartsWith("BE4:$($version):") -or
                            !(($settings.Length -eq 4 -and $settings[0] -ceq 'BPK3') -or
                              ($settings.Length -eq 14 -and $settings[0] -ceq 'BPK4'))) { throw 'Unexpected committed preview' }
                        $effective = if ($AssetGroup) { $AssetGroup } else { $settings[2] }
                        $details = " speed=$($settings[3]) group=$effective"
                        if ($settings[0] -ceq 'BPK4') { $details+=" particles=$($settings[4]) canvas=$($settings[5])" }
                    }
                    "committed=$version elapsedMs=$($timer.ElapsedMilliseconds)$details"
                }
                $failed = $false
                if ($MaxCommits -and $version -ge $MaxCommits) { break }
                if ($Launch -and !$client) {
                    $start = [Diagnostics.ProcessStartInfo]::new((Get-Item -LiteralPath $Player).FullName)
                    $start.UseShellExecute = $false
                    if ($EditorPlay) {
                        # Only the account persists. The child retains the private Live cache below.
                        if (![IO.Path]::IsPathFullyQualified($env:LOCALAPPDATA)) { throw 'Missing local Editor profile root' }
                        $accounts = [IO.Directory]::CreateDirectory((Join-Path $env:LOCALAPPDATA 'BlackEngine/EditorPlayers'))
                        foreach ($arg in '--player-id','p1','--profile-root',$accounts.FullName) { $start.ArgumentList.Add($arg) }
                        $start.WindowStyle = [Diagnostics.ProcessWindowStyle]::Hidden
                    }
                    $start.Environment['LOCALAPPDATA'] = $profile
                    $client = [Diagnostics.Process]::Start($start)
                    if ($EditorPlay -or $ReportPlayer) { "editor-play-pid=$($client.Id)" }
                    if ($code) { "code-watch pid=$($client.Id) digest=$($code.Applied)" }
                }
            } catch {
                if ($MaxCommits -eq 1 -or ($Launch -and !$client -and $version -gt 0)) { throw }
                if (!$failed) { Write-Warning "Keeping last preview: $($_.Exception.Message)" }
                $failed = $true
            }
        }
        if ($client -and $client.HasExited) {
            if ($client.ExitCode) { throw "Preview failed: $($client.ExitCode)" }
            break
        }
        if ($code -and $client) { Update-CodeWatch $code }
        $eventInfo = $watch.WaitForChanged([IO.WatcherChangeTypes]::All,200)
        if (!$eventInfo.TimedOut) {
            Start-Sleep -Milliseconds 80
            $changed=[IO.Path]::Combine($watch.Path,$eventInfo.Name)
            $dirty = $failed -or !$inputs -or $inputs.ContainsKey($changed) -or ($Project -and $changed -eq $particlePath)
            if ($code -and $eventInfo.Name -match '^(?:src(?:[\\/]|$)|wang\.toml$|vendor(?:$|[\\/]Framework233-BlackEngine(?:[\\/]|$)))') {
                $code.Dirty=$true
            }
        }
        # Detect missed notifications, saves during cooking and timestamp-preserving edits.
        if ($audit.ElapsedMilliseconds -ge 3000) {
            if ($code) { $code.Dirty=$true }
            try { $dirty = $dirty -or $failed -or (Sources-Changed) } catch { $dirty = $true }
            $audit.Restart()
        }
    } while ($true)
} finally {
    if ($code) { Close-CodeWatch $code }
    if ($watch) { $watch.Dispose() }
    if ($client) { $client.Dispose() }
    $key.Dispose()
}
