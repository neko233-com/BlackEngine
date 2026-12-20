#requires -Version 7.5
# Build a hot-reloadable wanglib/2 (`.wanglib`, `WANGLIB\x02`) archive for a
# staged gameplay package.
#
# wanglib/2 is the only supported archive format. The wrapper always forwards
# `--format 2` to `wang build-lib`; legacy format 1 (source archive) and its
# fallback path are removed. A compiler without `--format` support or a failed
# format-2 build is a hard error, never a silent downgrade.
#
# The CLI default output (`build/<name>.wanglib`) is preserved unless -Out is
# given. No Python; child processes stay hidden via the shared process guard.

param(
    [Parameter(Mandatory)][string]$Source,
    [string]$Out,
    # Kept for callers that pass the flag explicitly; format 1 is rejected.
    [ValidateSet(2)][int]$Format = 2,
    # build-lib CLI accepts only server/android/ios (app is a self-contained VM
    # archive role, not a library target); keep the gate in step with the CLI.
    [ValidateSet('server', 'android', 'ios')][string]$Target = 'server',
    [switch]$DryRun,
    [string]$WangExe
)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/wang.ps1"

if ($env:BE_WANGLIB_FORMAT -and $env:BE_WANGLIB_FORMAT -ne '2') {
    throw "Unsupported BE_WANGLIB_FORMAT=$($env:BE_WANGLIB_FORMAT): format 1 was removed; wanglib/2 is the only format"
}

$wang = if ($WangExe) { $WangExe } else { Get-Wang }

# Probe whether this CLI build knows `--format`; old CLIs are a hard error.
$help = ''
try { $help = (& $wang build-lib --help 2>&1 | Out-String) } catch { $help = '' }
$supportsFormat = $help -match '--format'
if (-not $supportsFormat) {
    throw 'wang CLI lacks build-lib --format; wanglib/2 is required and no format-1 fallback exists'
}

$argvList = @('build-lib', $Source)
if ($Out) { $argvList += @('-o', $Out) }
$argvList += @('--target', $Target, '--format', '2')

if ($DryRun) {
    return [pscustomobject]@{
        Wang           = $wang
        Source         = $Source
        Out            = $Out
        Format         = 2
        SupportsFormat = $true
        Args           = $argvList
    }
}

$timeout = 600
Invoke-BeProcess $wang $argvList $timeout | ForEach-Object { Write-Host $_ }

[pscustomobject]@{
    Out    = $Out
    Format = 2
}