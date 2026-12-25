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
    [string]$Target = 'x86_64-pc-windows-msvc',
    [switch]$UseHostWang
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
    throw 'Pass -WangLinux or set WANG_LINUX_EXE to a Linux x86_64 Release such as ../wang/target/x86_64-unknown-linux-musl/release/wang. For a native host build use pwsh -NoProfile -File ./tools/be.ps1 build.'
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

$mounts = @('--mount', "type=bind,source=$root,target=/work")
$hostWang = ''
if ($UseHostWang -and !$NoBuild) {
    . "$PSScriptRoot/../scripts/guard.ps1"
    $hostWang = Get-Wang
    $targetCc = if ($env:TARGET_CC) { $env:TARGET_CC } else {
        $cmd = Get-Command 'x86_64-w64-mingw32-gcc' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($cmd) { $cmd.Source } else { '/opt/homebrew/bin/x86_64-w64-mingw32-gcc' }
    }
    if (!(Test-Path -LiteralPath $targetCc -PathType Leaf)) { throw "Windows cross C compiler not found: $targetCc" }
} elseif (!$NoBuild) {
    $wangL = Resolve-WangLinuxExe
    $wangDir = Split-Path -Parent $wangL
    $wangName = Split-Path -Leaf $wangL
    $mounts += @('--mount', "type=bind,source=$wangDir,target=/opt/wang,readonly")
}
$kiriExe = Resolve-KiriExe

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
    if ($UseHostWang) {
        $env:TARGET_CC = $targetCc
        try {
            $raw = & $hostWang build-bin $entryFull '--target' $Target '--no-plugins' '-o' $outFull 2>&1
            $res = [pscustomobject]@{ ExitCode = $LASTEXITCODE; Lines = @($raw | ForEach-Object { $_.ToString() }); Text = ($raw -join "`n") }
        } finally { Remove-Item Env:TARGET_CC -ErrorAction SilentlyContinue }
    } else {
        $buildArgs = @('run', '--rm', '--platform', 'linux/amd64', '-w', '/work') + $mounts + @(
            '-e', 'TARGET_CC=x86_64-w64-mingw32-gcc',
            $Image,
            "/opt/wang/$wangName", 'build-bin', $entryRel, '--target', $Target, '--no-plugins', '-o', $outRel
        )
        if ($FastCompile) { $buildArgs += '--fast-compile' }
        $res = Invoke-Kiri $buildArgs
    }
    if ($res.ExitCode -ne 0) {
        throw "Windows build failed (exit $($res.ExitCode)):`n$($res.Text)"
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
    if ($UseHostWang) {
        # The current Windows AOT runtime resolves its sandbox root from cwd and
        # rejects bind-mount reparse attributes. Stage inputs in a real /tmp
        # directory inside Kiri, run Wine there, then copy outputs back.
        $wineRoot = '/tmp/be-wine'
        $exeStage = "$wineRoot/blackengine.exe"
        $setup = @('set -e', "mkdir -p $wineRoot", "cp /work/$exeRel $exeStage")
        $wineCwd = $wineRoot
        if ($workingRel -and $workingRel -ne '.') {
            $setup += 'cp -R ' + "'/work/$workingRel/.'" + ' ' + "'$wineRoot/'"
        }
        $mapped = @()
        $outputs = @()
        foreach ($arg in $containerArgs) {
            $looksLikePath = $arg.Contains('/') -or $arg -match '\.[A-Za-z0-9]+$'
            if ($looksLikePath) {
                $local = if ($workingRel -and $workingRel -ne '.' -and !$arg.Contains('/')) {
                    Join-Path (Join-Path $root $workingRel) $arg
                } else { Join-Path $root $arg }
                $relativeStage = if ($workingRel -and $workingRel -ne '.' -and !$arg.Contains('/')) {
                    "$workingRel/$arg"
                } else { $arg }
                if (Test-Path -LiteralPath $local) {
                    $item = Get-Item -LiteralPath $local
                    $stageDir = if ($item.PSIsContainer) { $relativeStage } else { Split-Path -Parent $relativeStage }
                    $sourceDir = if ($item.PSIsContainer) { $local } else { $item.DirectoryName }
                    $sourceRel = [IO.Path]::GetRelativePath($root, $sourceDir).Replace('\', '/')
                    $setup += "mkdir -p `"$wineRoot/$(Split-Path -Parent $stageDir)`""
                    $setup += "cp -R `"/work/$sourceRel`" `"$wineRoot/$stageDir`""
                    $mapped += $relativeStage
                } else {
                    $setup += "mkdir -p `"$wineRoot/$(Split-Path -Parent $relativeStage)`""
                    $mapped += $relativeStage
                    $outputs += $relativeStage
                }
            } else { $mapped += $arg }
        }
        $outList = @($outputs | ForEach-Object { "'" + $_ + "'" }) -join ' '
        $winRoot = 'Z:' + $wineRoot.Replace('/', '\')
        $copyBack = ''
        if ($workingRel -and $workingRel -ne '.') {
            $copyBack = '; rm -f "' + $wineRoot + '/blackengine.exe"; [ "$rc" -eq 0 ] && cp -R "' + $wineRoot + '/." "/work/' + $workingRel + '/"' 
        }
        if ($outList) {
            $copyBack += '; for f in ' + $outList + '; do [ -e "' + $wineRoot + '/$f" ] && mkdir -p "/work/$(dirname "$f")" && cp -R "' + $wineRoot + '/$f" "/work/$f"; done'
        }
        $script = ($setup -join '; ') + '; cd "' + $wineCwd + '"; W=$(command -v wine64-stable || command -v wine64 || command -v wine || echo /usr/lib/wine/wine64); set +e; WINEDEBUG=-all WINEPREFIX=/tmp/wine WINEARCH=win64 "$W" "' +
            $winRoot + '\blackengine.exe" "$@"; rc=$?' + $copyBack + '; exit $rc'
        $wineArgs = @('run', '--rm', '--platform', 'linux/amd64', '-w', $wineCwd) + $mounts + @(
            '-e', 'WINEDEBUG=-all', '-e', 'WINEPREFIX=/tmp/wine', '-e', 'WINEARCH=win64',
            '-e', "WANG_SANDBOX=$winRoot",
            $Image, 'sh', '-lc', $script, 'wine-runner'
        ) + $mapped
    } else {
        $wineScript = 'W=$(command -v wine64-stable || command -v wine64 || command -v wine || echo /usr/lib/wine/wine64); exec "$W" "$@"'
        $wineArgs = @('run', '--rm', '--platform', 'linux/amd64', '-w', $containerWorkDir) + $mounts + @(
            '-e', 'WINEDEBUG=-all', '-e', 'WINEPREFIX=/tmp/wine', '-e', 'WINEARCH=win64',
            $Image, 'sh', '-lc', $wineScript, 'wine-runner', "/work/$exeRel"
        ) + $containerArgs
    }
    $res = Invoke-Kiri $wineArgs
    $runExit = $res.ExitCode
    $runLines = $res.Lines
    if ($runExit -ne 0 -and !$AllowRunFailure) {
        throw "Windows executable failed under Wine (exit $runExit):`n$($res.Text)`nSCRIPT: $script"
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
