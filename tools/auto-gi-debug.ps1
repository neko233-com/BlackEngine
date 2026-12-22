#requires -Version 7.5
# AutoGi debug harness: VM/native dump parity plus day/night PNG artifacts.
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
Push-Location $root
try {
    . ./scripts/guard.ps1
    if (!$env:WANG_EXE) {
        $candidate = Join-Path $root "../wang/target/release/wang"
        if (Test-Path -LiteralPath $candidate) { $env:WANG_EXE = (Resolve-Path $candidate).Path }
    }
    $w = Get-Wang
    $run = New-BeRunCache
    try {
        $work = $run.FullName
        $out = Join-Path $root "build/auto-gi-debug"
        if (Test-Path -LiteralPath $out) { Remove-Item -LiteralPath $out -Recurse -Force }
        $vm = Invoke-BeProcess $w @("run", "tests/AutoGiDebug.wang") 120 -SlotWaitSeconds 30
        $bin = Join-Path $work "debug-bin"
        Invoke-BeProcess $w @("build-bin", "tests/AutoGiDebug.wang", "--backend", "native", "--no-plugins", "-o", $bin) 180 -SlotWaitSeconds 30 | Out-Null
        $native = Invoke-BeProcess (Join-Path $bin "blackengine") @() 60 -SlotWaitSeconds 30
        $vmText = @($vm | Where-Object { $_ -like "auto-gi*" }) -join "`n"
        $ntText = @($native | Where-Object { $_ -like "auto-gi*" }) -join "`n"
        if ($vmText -cne $ntText) {
            throw "AutoGi debug VM/native mismatch`nVM:`n$vmText`nNative:`n$ntText"
        }
        $day = Join-Path $out "day.png"
        $night = Join-Path $out "night.png"
        if (!(Test-Path -LiteralPath $day) -or !(Test-Path -LiteralPath $night)) {
            throw "AutoGi debug PNGs missing under $out"
        }
        $vm | ForEach-Object { if ($_ -notlike "auto-gi*") { Write-Output $_ } }
        [ordered]@{ ok = $true; day = (Get-FileHash -LiteralPath $day -Algorithm SHA256).Hash.ToLowerInvariant(); night = (Get-FileHash -LiteralPath $night -Algorithm SHA256).Hash.ToLowerInvariant(); out = $out } | ConvertTo-Json -Compress
    } finally {
        Close-BeRunCache $run
    }
} finally {
    Pop-Location
}
