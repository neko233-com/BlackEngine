# BlackEngine build entry — native AOT, no CI, no MSVC needed for the Cranelift path.
# Idempotent: safe to re-run. Exits non-zero on any failure.
param(
    [string]$Entry = "src\main.wang",
    [string]$Out = "build\be",
    [switch]$Quiet
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$wang = Join-Path $env:USERPROFILE "Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
if (-not (Test-Path -LiteralPath $wang)) {
    $wang = "C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\release\wang.exe"
}
if (-not (Test-Path -LiteralPath $wang)) {
    throw "wang.exe not found; build the compiler first (cargo build in the wang repo)"
}

Push-Location $root
try {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $entryPath = Join-Path $root $Entry
    $outPath = Join-Path $root $Out
    if (-not $Quiet) { "build: $Entry -> $Out" }

    $out = & $wang build-bin $entryPath --backend native --no-plugins -o $outPath 2>&1
    $code = $LASTEXITCODE
    if (-not $Quiet) { $out | ForEach-Object { "  $_" } }
    if ($code -ne 0) { throw "build-bin failed with exit code $code" }

    $exe = Get-ChildItem -LiteralPath $outPath -Filter *.exe | Select-Object -First 1
    if (-not $exe) { throw "build-bin reported success but no .exe in $outPath" }

    $sw.Stop()
    $mb = [math]::Round($exe.Length / 1MB, 2)
    if ($mb -lt 0.01) { $mb = 0.01 }
    "ok: $($exe.FullName)  $mb MB  $([int]$sw.Elapsed.TotalMilliseconds) ms"
}
finally {
    Pop-Location
}
