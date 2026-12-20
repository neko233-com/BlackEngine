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
    [string]$Out = "build/bench.txt"
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot

. "$PSScriptRoot/guard.ps1"
$wang = Get-Wang

Push-Location $root
try {
    # ---- clean prior artifacts (idempotent) --------------------------------
    $benchDir = Join-Path $root "build/bench"
    if (Test-Path -LiteralPath $benchDir) {
        Remove-Item -LiteralPath $benchDir -Recurse -Force
    }
    $outFile = Join-Path $root $Out
    if (Test-Path -LiteralPath $outFile) {
        Remove-Item -LiteralPath $outFile -Force
    }

    # ---- native AOT build ---------------------------------------------------
    "== native AOT build =="
    $build = Invoke-BeBuildBin -Wang $wang -Entry (Join-Path $root 'benchmarks/Bench.wang') -OutDir $benchDir `
        -ExtraArgs @('--backend', 'native', '--no-plugins') -TimeoutSeconds 600 -Root $root
    $build.Lines | ForEach-Object { "  $_" }
    if ($build.Cached) { "  cached: $($build.Key.Substring(0, 12))  $($build.ElapsedMs) ms" }
    $exe = $build.Exe
    $mb = [math]::Round($exe.Length / 1MB, 2)
    if ($mb -lt 0.01) { $mb = 0.01 }

    # ---- native benchmark ----------------------------------------------------
    "== native benchmark =="
    $native = Invoke-BeProcess $exe.FullName @('--frames', "$Frames") 600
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
        $interpFile = Join-Path $root "build/bench-interp.txt"
        if (Test-Path -LiteralPath $interpFile) {
            Remove-Item -LiteralPath $interpFile -Force
        }
        $interp = Invoke-BeProcess $wang @('run', 'benchmarks/Bench.wang', '--', '--interp') 600
        $interp | ForEach-Object { $lines += "  $_" }
        $interp | Set-Content -LiteralPath $interpFile -Encoding utf8
    }

    $lines | Set-Content -LiteralPath $outFile -Encoding utf8
    "wrote: $outFile"

    "all benchmarks done"
}
finally {
    Pop-Location
}
