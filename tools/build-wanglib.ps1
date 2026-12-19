#requires -Version 7.5
# Build a hot-reloadable `.wanglib` archive for a staged gameplay package.
#
# Thin wrapper over `wang build-lib`. The archive format is configurable:
#   * -Format 1 (default; env BE_WANGLIB_FORMAT=1) — existing source archive;
#   * -Format 2 — wanglib/2 hybrid bytecode image, when the wang CLI supports it.
#
# Old CLIs without `--format` are tolerated: the wrapper probes `--help` first,
# and a failed format-2 invocation falls back to format 1 with a warning.
# The CLI default output (`build/<name>.wanglib`) is preserved unless -Out is
# given. No Python; child processes stay hidden via the shared process guard.

param(
    [Parameter(Mandatory)][string]$Source,
    [string]$Out,
    [ValidateRange(1, 2)][int]$Format = $(if ($env:BE_WANGLIB_FORMAT) { [int]$env:BE_WANGLIB_FORMAT } else { 1 }),
    # build-lib CLI accepts only server/android/ios (app is a self-contained VM
    # archive role, not a library target); keep the gate in step with the CLI.
    [ValidateSet('server', 'android', 'ios')][string]$Target = 'server',
    [switch]$Provenance,
    [switch]$DryRun,
    [string]$WangExe
)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/wang.ps1"

function New-BuildLibArgv([int]$Effective, [bool]$WithFormat) {
    $list = @('build-lib', $Source)
    if ($Out) { $list += @('-o', $Out) }
    $list += @('--target', $Target)
    # --provenance is only valid on the source archive (format 1); never forward it to format 2.
    if ($Provenance -and -not $WithFormat) { $list += '--provenance' }
    if ($WithFormat) { $list += @('--format', "$Effective") }
    return ,$list
}

$wang = if ($WangExe) { $WangExe } else { Get-Wang }

# Probe whether this CLI build knows `--format`.
$help = ''
try { $help = (& $wang build-lib --help 2>&1 | Out-String) } catch { $help = '' }
$supportsFormat = $help -match '--format'

$effective = $Format
$fallback = $false
if ($Format -eq 2 -and -not $supportsFormat) {
    $effective = 1
    $fallback = $true
    Write-Warning 'wang CLI lacks --format; falling back to wanglib format 1 (requested format 2).'
}

$argvList = New-BuildLibArgv $effective ($effective -eq 2)

if ($DryRun) {
    return [pscustomobject]@{
        Wang            = $wang
        Source          = $Source
        Out             = $Out
        RequestedFormat = $Format
        Format          = $effective
        Fallback        = $fallback
        SupportsFormat  = $supportsFormat
        Args            = $argvList
    }
}

$timeout = 600
try {
    Invoke-BeProcess $wang $argvList $timeout | ForEach-Object { Write-Host $_ }
} catch {
    if ($effective -ne 2) { throw }
    # Retry without --format: an old CLI rejected the unknown flag.
    Write-Warning "wang build-lib --format 2 failed; falling back to format 1. $_"
    $argv1 = New-BuildLibArgv 1 $false
    Invoke-BeProcess $wang $argv1 $timeout | ForEach-Object { Write-Host $_ }
    $effective = 1
    $fallback = $true
}

[pscustomobject]@{
    Out             = $Out
    Format          = $effective
    RequestedFormat = $Format
    Fallback        = $fallback
}
