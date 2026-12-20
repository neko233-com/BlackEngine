#requires -Version 7.5
# Cross-compile a Wang entry for Windows x86_64 from macOS/Linux using Kiri
# (linux/amd64 container with MinGW + Wine), optionally running the PE under Wine.
param(
    [Parameter(Mandatory = $true)][string]$Entry,
    [string]$OutDir = '',
    [switch]$Run,
    [switch]$NoBuild,
    [string[]]$RunArgs = @(),
    [string]$WorkingDir = '',
    [switch]$AllowRunFailure,
    [switch]$FastCompile,
    [string]$Image = 'blackengine-kiri-windows:local',
    [string]$Kiri = '',
    [string]$WangLinux = '',
    [string]$Target = 'x86_64-pc-windows-msvc'
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path -Parent $PSScriptRoot

function Resolve-KiriExe {
    if ($Kiri) {
        if (!(Test-Path -LiteralPath $Kiri -PathType Leaf)) { throw "Kiri binary not found: $Kiri" }
        return (Get-Item -LiteralPath $Kiri).FullName
    }
    if ($env:KIRI_EXE) {
        if (!(Test-Path -LiteralPath $env:KIRI_EXE -PathType Leaf)) { throw "Invalid KIRI_EXE: $($env:KIRI_EXE)" }
        return (Get-Item -LiteralPath $env:KIRI_EXE).FullName
    }
    foreach ($name in 'kiri', 'kiri.exe') {
        $cmd = Get-Command $name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($cmd) { return $cmd.Source }
    }
    foreach ($candidate in '/opt/homebrew/bin/kiri', '/usr/local/bin/kiri', "$HOME/.local/bin/kiri") {
        if (Test-Path -LiteralPath $candidate -PathType Leaf) { return $candidate }
    }
    throw 'Kiri not found. Install Kiri or set KIRI_EXE.'
}

function Resolve-WangLinuxExe {
    if ($WangLinux) {
        if (!(Test-Path -LiteralPath $WangLinux -PathType Leaf)) { throw "Linux Wang binary not found: $WangLinux" }
        return (Get-Item -LiteralPath $WangLinux).FullName
    }
    if ($env:WANG_LINUX_EXE) {
        if (!(Test-Path -LiteralPath $env:WANG_LINUX_EXE -PathType Leaf)) { throw "Invalid WANG_LINUX_EXE: $($env:WANG_LINUX_EXE)" }
        return (Get-Item -LiteralPath $env:WANG_LINUX_EXE).FullName
    }
    $candidates = @(
        (Join-Path $root 'build/wang-linux-x64'),
        (Join-Path $HOME 'Projects/wang-bin/wang-linux-x64'),
        (Join-Path $HOME 'Desktop/Code/Wang-Projects/wang/target/x86_64-unknown-linux-musl/release/wang')
    )
    foreach ($candidate in $candidates) {
        if (Test-Path -LiteralPath $candidate -PathType Leaf) { return (Get-Item -LiteralPath $candidate).FullName }
    }
    throw 'Linux x86_64 wang compiler not found. Set WANG_LINUX_EXE or pass -WangLinux.'
}

function Resolve-RepoPath([string]$Path, [string]$Base, [string]$Label) {
    if (![IO.Path]::IsPathRooted($Path)) { $Path = Join-Path $Base $Path }
    $full = [IO.Path]::GetFullPath($Path)
    $baseFull = [IO.Path]::GetFullPath($Base).TrimEnd('/', '\')
    $prefix = $baseFull + [IO.Path]::DirectorySeparatorChar
    if ($full -cne $baseFull -and !$full.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) {
        throw "$Label must stay inside $Base`: $Path"
    }
    return $full
}

function Convert-RunArg([string]$Arg) {
    if ([string]::IsNullOrEmpty($Arg)) { return $Arg }
    $rootFull = [IO.Path]::GetFullPath($root).TrimEnd('/', '\')
    if ($Arg.StartsWith($rootFull, [StringComparison]::OrdinalIgnoreCase)) {
        $rel = [IO.Path]::GetRelativePath($rootFull, $Arg)
        if ($rel.StartsWith('..') -or [IO.Path]::IsPathRooted($rel)) { throw "RunArg escapes repository: $Arg" }
        return $rel.Replace('\', '/')
    }
    if ([IO.Path]::IsPathRooted($Arg)) { throw "RunArg outside repository is not mounted into Kiri: $Arg" }
    return $Arg.Replace('\', '/')
}

$root = [IO.Path]::GetFullPath($root)
$entryFull = Resolve-RepoPath $Entry $root 'Entry'
if (!(Test-Path -LiteralPath $entryFull -PathType Leaf)) { throw "Entry not found: $entryFull" }
$entryItem = Get-Item -LiteralPath $entryFull
if ($entryItem.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Refusing linked entry: $entryFull" }
$entryRel = [IO.Path]::GetRelativePath($root, $entryFull).Replace('\', '/')

if (!$OutDir) {
    $stem = [IO.Path]::GetFileNameWithoutExtension($entryFull)
    $OutDir = "build/cross-windows/$stem"
}
$outFull = Resolve-RepoPath $OutDir $root 'OutDir'
if (Test-Path -LiteralPath $outFull) {
    $outItem = Get-Item -LiteralPath $outFull
    if (!($outItem.Attributes -band [IO.FileAttributes]::Directory)) { throw "OutDir is not a directory: $outFull" }
    if ($outItem.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Refusing linked OutDir: $outFull" }
} else {
    [void][IO.Directory]::CreateDirectory($outFull)
}
$outRel = [IO.Path]::GetRelativePath($root, $outFull).Replace('\', '/')
$exeRel = "$outRel/blackengine.exe"
$exeFull = Join-Path $outFull 'blackengine.exe'
$containerWorkDir = '/work'
$workingRel = ''
if ($WorkingDir) {
    $workingFull = Resolve-RepoPath $WorkingDir $root 'WorkingDir'
    if (!(Test-Path -LiteralPath $workingFull -PathType Container)) { throw "WorkingDir not found: $workingFull" }
    $workingItem = Get-Item -LiteralPath $workingFull
    if ($workingItem.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Refusing linked WorkingDir: $workingFull" }
    $workingRel = [IO.Path]::GetRelativePath($root, $workingFull).Replace('\', '/')
    $containerWorkDir = if ($workingRel -eq '.') { '/work' } else { "/work/$workingRel" }
}

$kiriExe = Resolve-KiriExe
$wangL = Resolve-WangLinuxExe
$wangDir = Split-Path -Parent $wangL
$wangName = Split-Path -Leaf $wangL
$mounts = @(
    '--mount', "type=bind,source=$root,target=/work",
    '--mount', "type=bind,source=$wangDir,target=/opt/wang,readonly"
)

function Invoke-Kiri([string[]]$KiriArgs) {
    $raw = & $kiriExe @KiriArgs 2>&1
    $exit = $LASTEXITCODE
    $lines = @($raw | ForEach-Object { $_.ToString() })
    return [pscustomobject]@{ ExitCode = $exit; Lines = $lines; Text = ($lines -join "`n") }
}

$built = $false
if (!$NoBuild) {
    if (Test-Path -LiteralPath $exeFull -PathType Leaf) {
        $stale = Get-Item -LiteralPath $exeFull
        if ($stale.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Refusing linked executable: $exeFull" }
        Remove-Item -LiteralPath $exeFull -Force
    }
    $buildArgs = @('run', '--rm', '--platform', 'linux/amd64', '-w', '/work') + $mounts + @(
        '-e', 'TARGET_CC=x86_64-w64-mingw32-gcc',
        $Image,
        "/opt/wang/$wangName", 'build-bin', $entryRel, '--target', $Target, '--no-plugins', '-o', $outRel
    )
    if ($FastCompile) { $buildArgs += '--fast-compile' }
    $res = Invoke-Kiri $buildArgs
    if ($res.ExitCode -ne 0) {
        throw "Kiri Windows build failed (exit $($res.ExitCode)):`n$($res.Text)"
    }
    if (!(Test-Path -LiteralPath $exeFull -PathType Leaf)) {
        throw "Build reported success but $exeFull is missing.`n$($res.Text)"
    }
    $built = $true
} elseif (!(Test-Path -LiteralPath $exeFull -PathType Leaf)) {
    throw "-NoBuild requires an existing executable: $exeFull"
}

$runExit = $null
$runLines = @()
$ran = $false
if ($Run) {
    $ran = $true
    $containerArgs = @($RunArgs | ForEach-Object { Convert-RunArg $_ })
    $wineScript = 'W=$(command -v wine64-stable || command -v wine64 || command -v wine || echo /usr/lib/wine/wine64); exec "$W" "$@"'
    $wineArgs = @('run', '--rm', '--platform', 'linux/amd64', '-w', $containerWorkDir) + $mounts + @(
        '-e', 'WINEDEBUG=-all', '-e', 'WINEPREFIX=/tmp/wine', '-e', 'WINEARCH=win64',
        $Image, 'sh', '-lc', $wineScript, 'wine-runner', "/work/$exeRel"
    ) + $containerArgs
    $res = Invoke-Kiri $wineArgs
    $runExit = $res.ExitCode
    $runLines = $res.Lines
    if ($runExit -ne 0 -and !$AllowRunFailure) {
        throw "Windows executable failed under Wine (exit $runExit):`n$($res.Text)"
    }
}

$exeInfo = Get-Item -LiteralPath $exeFull
$result = [ordered]@{
    format = 'blackengine.cross-windows/1'
    ok = $true
    target = $Target
    entry = $entryRel
    exe = $exeRel
    exeBytes = $exeInfo.Length
    workingDir = $(if ($workingRel) { $workingRel } else { '.' })
    built = $built
    ran = $ran
    runExitCode = $runExit
    runOutput = ($runLines -join "`n")
}
$result | ConvertTo-Json -Compress