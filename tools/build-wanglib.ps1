#requires -Version 7.5
# Build a hot-reloadable wanglib/2 (`.wanglib`, `WANGLIB\x02`) archive for a
# staged gameplay package.
#
# wanglib/2 is the only supported archive format and is now the upstream
# `wang build-lib` default (`--format 2`; format 1 is deprecated/rejected by
# BlackEngine). The wrapper no longer forwards an explicit `--format 2` hack;
# it verifies the CLI help advertises default 2 and fails hard otherwise.
# Legacy format 1 (source archive) and its fallback path are removed.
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

# Probe that this CLI build defaults `build-lib --format` to 2; old CLIs
# (default 1) are a hard error so we never silently emit a legacy archive.
$help = ''
try { $help = (& $wang build-lib --help 2>&1 | Out-String) } catch { $help = '' }
$supportsFormat = ($help -match '--format') -and ($help -match 'default:\s*2')
if (-not $supportsFormat) {
    throw 'wang CLI build-lib --format does not default to 2; upgrade the compiler (format 1 is not supported)'
}

$argvList = @('build-lib', $Source)
if ($Out) { $argvList += @('-o', $Out) }
$argvList += @('--target', $Target)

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