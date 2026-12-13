#requires -Version 7.5
# Local editing loop. Never touches the installed player's signed cache.
param(
    [string]$Scene = "$PSScriptRoot/../assets/player.scene.json",
    [string]$Preview = "$PSScriptRoot/../build/preview/active.bemesh",
    [switch]$Launch,
    [string]$Player,
    [switch]$Once,
    [string]$Texture,
    [string]$Audio
)
$ErrorActionPreference = 'Stop'
if ($Launch) {
    if (!$IsWindows -or $Once) { throw 'Launch requires Windows and watch mode' }
    $profile = [IO.Directory]::CreateDirectory("$PSScriptRoot/../build/preview/$([guid]::NewGuid().ToString('N'))").FullName
    $Preview = "$profile/BlackEngine/Player/active.bemesh"
    if (!$Player) {
        $Player = "$profile/native/LivePlayer.exe"
        & "$PSScriptRoot/windows/build.ps1" -OutDir "$profile/native" -PreviewOnly
        if ($LASTEXITCODE -or ![IO.File]::Exists($Player)) { throw 'Live player build failed' }
    }
}
function Watch-Asset([string]$Kind, [string]$Path, [string]$Target) {
    $source = (Get-Item -LiteralPath $Path).FullName
    $watch = [IO.FileSystemWatcher]::new([IO.Path]::GetDirectoryName($source), [IO.Path]::GetFileName($source))
    $watch.NotifyFilter = 'LastWrite, FileName, Size'
    return @{ Kind=$Kind; Source=$source; Target=$Target; Watch=$watch; Hash=''; Dirty=$true; Dependencies=@(); Stamp='' }
}
function Dependency-Stamp($Paths) {
    # No PCM reads during idle audits. The importer rechecks containment and format.
    return ($(foreach ($path in $Paths) {
        $file = [IO.FileInfo]::new($path)
        if ($file.Exists) { "$($file.LastWriteTimeUtc.Ticks):$($file.Length)" } else { 'absent' }
    }) -join '|')
}
$process = $null
$assets = @()
try {
    $assets += Watch-Asset 'scene' $Scene $Preview
    if ($Audio) {
        $assets += Watch-Asset 'audio' $Audio ([IO.Path]::ChangeExtension($Preview, '.beaudio'))
    }
    if ($Texture) {
        $assets += Watch-Asset 'texture' $Texture ([IO.Path]::ChangeExtension($Preview, '.betex'))
    }
    $audit = [Diagnostics.Stopwatch]::StartNew()
    do {
        # A broken edit does not block other assets.
        foreach ($asset in $assets) {
            if (!$asset.Dirty) { continue }
            $asset.Dirty = $false
            try {
                $hash = (Get-FileHash -LiteralPath $asset.Source -Algorithm SHA256).Hash
                if ($hash -eq $asset.Hash -and (Dependency-Stamp $asset.Dependencies) -eq $asset.Stamp) { continue }
                $asset.Hash = $hash
                $timer = [Diagnostics.Stopwatch]::StartNew()
                if ($asset.Kind -eq 'scene') {
                    $deps = @()
                    & "$PSScriptRoot/cook-scene.ps1" -Scene $asset.Source -OutFile $asset.Target -Independent -Dependencies ([ref]$deps)
                    $asset.Dependencies = $deps
                    $asset.Stamp = Dependency-Stamp $deps
                } elseif ($asset.Kind -eq 'audio') {
                    $deps = @()
                    & "$PSScriptRoot/cook-audio.ps1" -Audio $asset.Source -OutFile $asset.Target -Dependencies ([ref]$deps)
                    $asset.Dependencies = $deps
                    $asset.Stamp = Dependency-Stamp $deps
                } else {
                    $deps = @()
                    & "$PSScriptRoot/cook-texture.ps1" -Texture $asset.Source -OutFile $asset.Target -Dependencies ([ref]$deps)
                    $asset.Dependencies = $deps
                    $asset.Stamp = Dependency-Stamp $deps
                }
                "$($asset.Kind)=$($hash.Substring(0,12)) cookMs=$($timer.ElapsedMilliseconds)"
            } catch {
                if ($Once) { throw }
                $asset.Hash = '' # retry newly referenced missing models, WAVs or layers
                Write-Warning "Keeping last good $($asset.Kind): $($_.Exception.Message)"
            }
        }
        if ($Once) { break }
        if ($Launch -and !$process) {
            $start = [Diagnostics.ProcessStartInfo]::new((Get-Item -LiteralPath $Player).FullName)
            $start.UseShellExecute = $false
            $start.Environment['LOCALAPPDATA'] = $profile
            $process = [Diagnostics.Process]::Start($start)
        }
        if ($Launch -and $process.HasExited) { break }
        # Atomic renames, notifications lost while cooking, and changes in a different directory.
        foreach ($asset in $assets) {
            $eventInfo = $asset.Watch.WaitForChanged([IO.WatcherChangeTypes]::All, 125)
            if (!$eventInfo.TimedOut) {
                Start-Sleep -Milliseconds 65
                $asset.Dirty = $true
            }
        }
        if ($audit.ElapsedMilliseconds -ge 1000) {
            foreach ($asset in $assets) { $asset.Dirty = $true }
            $audit.Restart()
        }
    } while ($true)
} finally {
    foreach ($asset in $assets) { $asset.Watch.Dispose() }
    if ($process) { $process.Dispose() }
}
