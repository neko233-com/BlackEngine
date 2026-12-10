# BlackEngine benchmark runner — one command: native AOT build -> run -> report.
#
# Idempotent: stale build\bench and build\bench.txt are removed before each run,
# so repeated invocations never stack dirty data.
#
# Usage:
#   .\scripts\bench.ps1                  # native AOT bench + interpreter附注
#   .\scripts\bench.ps1 -SkipInterp      # native only
#   .\scripts\bench.ps1 -Frames 5       # samples per cell (default 3)

param(
    [int]$Frames = 3,
    [switch]$SkipInterp,
    [string]$Out = "build\bench.txt"
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot

$wang = Join-Path $env:USERPROFILE "Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
if (-not (Test-Path -LiteralPath $wang)) {
    $wang = "C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\release\wang.exe"
}
if (-not (Test-Path -LiteralPath $wang)) {
    throw "wang.exe not found (debug or release); build the wang compiler first"
}

Push-Location $root
try {
    # ---- clean prior artifacts (idempotent) --------------------------------
    $benchDir = Join-Path $root "build\bench"
    if (Test-Path -LiteralPath $benchDir) {
        Remove-Item -LiteralPath $benchDir -Recurse -Force
    }
    $outFile = Join-Path $root $Out
    if (Test-Path -LiteralPath $outFile) {
        Remove-Item -LiteralPath $outFile -Force
    }

    # ---- native AOT build ---------------------------------------------------
    "== native AOT build =="
    $buildOut = & $wang build-bin benchmarks\bench.wang --backend native --no-plugins -o build\bench 2>&1
    $buildCode = $LASTEXITCODE
    $buildOut | ForEach-Object { "  $_" }
    if ($buildCode -ne 0) {
        throw "build-bin failed with exit code $buildCode"
    }

    $exe = Get-ChildItem -LiteralPath $benchDir -Filter *.exe | Select-Object -First 1
    if (-not $exe) {
        throw "build-bin reported success but no .exe in $benchDir"
    }
    $mb = [math]::Round($exe.Length / 1MB, 2)
    if ($mb -lt 0.01) { $mb = 0.01 }

    # ---- native benchmark ----------------------------------------------------
    "== native benchmark =="
    $native = & $exe --frames $Frames 2>&1
    $nativeCode = $LASTEXITCODE
    $native | ForEach-Object { "  $_" }

    # ---- assemble report -----------------------------------------------------
    $lines = @()
    $lines += "BlackEngine benchmark report"
    $lines += "generated: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
    $lines += "host: $([Environment]::OSVersion.VersionString)"
    $lines += "bench exe: $($exe.Name) ($mb MB)"
    $lines += "samples per cell: $Frames"
    $lines += ""
    $lines += $native

    # ---- interpreter附注 (reduced workload, not a native result) ------------
    if (-not $SkipInterp) {
        $lines += ""
        $lines += "== interpreter附注 (--interp, reduced workload; NOT a native number) =="
        $interpFile = Join-Path $root "build\bench-interp.txt"
        if (Test-Path -LiteralPath $interpFile) {
            Remove-Item -LiteralPath $interpFile -Force
        }
        $interp = & $wang run benchmarks\bench.wang -- --interp 2>&1
        $interp | ForEach-Object { $lines += "  $_" }
        $interp | Set-Content -LiteralPath $interpFile -Encoding utf8
    }

    $lines | Set-Content -LiteralPath $outFile -Encoding utf8
    "wrote: $outFile"

    if ($nativeCode -ne 0) {
        throw "native benchmark exited $nativeCode (one or more invariants FAILED)"
    }
    "all benchmarks done"
}
finally {
    Pop-Location
}
