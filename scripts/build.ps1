# BlackEngine build entry — native AOT, no CI, no MSVC needed for the Cranelift path.
# Idempotent and incrementally safe: content-keyed cache reuses only verified
# executables whose compiler, flags, config and module graph are unchanged.
param(
    [string]$Entry = "src/main.wang",
    [string]$Out = "build/be",
    [switch]$Quiet,
    [switch]$Force,
    [switch]$NoCache,
    [ValidateRange(1, 86400)][int]$TimeoutSeconds = 600
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
. "$PSScriptRoot/guard.ps1"
$wang = Get-Wang

$entryPath = if ([IO.Path]::IsPathRooted($Entry)) { $Entry } else { Join-Path $root $Entry }
$outPath = if ([IO.Path]::IsPathRooted($Out)) { $Out } else { Join-Path $root $Out }
if (-not $Quiet) { "build: $Entry -> $Out" }

$result = Invoke-BeBuildBin -Wang $wang -Entry $entryPath -OutDir $outPath -Root $root `
    -ExtraArgs @('--backend', 'native', '--no-plugins') -TimeoutSeconds $TimeoutSeconds -Force:$Force -NoCache:$NoCache
if (-not $Quiet -and $result.Lines.Count) { $result.Lines | ForEach-Object { "  $_" } }
if (-not $Quiet -and $result.Cached) { "  cached: key $($result.Key.Substring(0, 12))  ($($result.KeyMs) ms key, $($result.PublishMs) ms publish)" }

$mb = [math]::Round($result.Bytes / 1MB, 2)
if ($mb -lt 0.01) { $mb = 0.01 }
$mode = if ($result.Cached) { 'cached' } else { 'compiled' }
"ok: $($result.Exe.FullName)  $mb MB  $mode  $($result.ElapsedMs) ms  (key=$($result.KeyMs) compile=$($result.CompileMs) publish=$($result.PublishMs))"
