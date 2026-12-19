# BlackEngine build entry — native AOT, no CI, no MSVC needed for the Cranelift path.
# Idempotent: safe to re-run. Exits non-zero on any failure.
param(
    [string]$Entry = "src/main.wang",
    [string]$Out = "build/be",
    [switch]$Quiet,
    [ValidateRange(1, 86400)][int]$TimeoutSeconds = 600
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
. "$PSScriptRoot/guard.ps1"
$wang = Get-Wang

Push-Location $root
try {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $entryPath = Join-Path $root $Entry
    $outPath = Join-Path $root $Out
    if (-not $Quiet) { "build: $Entry -> $Out" }

    Invoke-BeProcess -FilePath $wang -TimeoutSeconds $TimeoutSeconds -ArgumentList @(
        'build-bin', $entryPath, '--backend', 'native', '--no-plugins', '-o', $outPath
    ) | ForEach-Object { if (!$Quiet) { "  $_" } }

    $exe = Get-BeBuiltExecutable $outPath 'blackengine'
    if (-not $exe) { $exe = Get-BeBuiltExecutable $outPath }
    if (-not $exe) { throw "build-bin reported success but no executable in $outPath" }

    $sw.Stop()
    $mb = [math]::Round($exe.Length / 1MB, 2)
    if ($mb -lt 0.01) { $mb = 0.01 }
    "ok: $($exe.FullName)  $mb MB  $([int]$sw.Elapsed.TotalMilliseconds) ms"
}
finally {
    Pop-Location
}
