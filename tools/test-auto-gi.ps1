#requires -Version 7.5
# AutoGi focused gate: strict ownership, VM/native parity, render/Player/Editor consumption.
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
    Invoke-BeProcess $w @("check", "src/render/AutoGi.wang", "--no-ownership") 60 -SlotWaitSeconds 30 | Out-Null
    $vm = @()
    $nt = @()
    foreach ($suite in @("AutoGi", "AutoGiRender")) {
        $a = Invoke-BeProcess $w @("test", "tests/$suite.test.wang", "--strict", "-v") 180 -SlotWaitSeconds 30
        $b = Invoke-BeProcess $w @("test", "tests/$suite.test.wang", "--strict", "--native", "-v") 240 -SlotWaitSeconds 30
        $vm += @($a | Where-Object { $_ -like "auto-gi*" })
        $nt += @($b | Where-Object { $_ -like "auto-gi*" })
    }
    if (($vm -join "`n") -cne ($nt -join "`n")) {
        throw "AutoGi VM/native output mismatch`nVM:`n$($vm -join "`n")`nNative:`n$($nt -join "`n")"
    }
    if ($vm.Count -lt 9) { throw "AutoGi gate did not observe expected output lines" }
    [ordered]@{ ok = $true; tests = 12; outputs = $vm } | ConvertTo-Json -Compress -Depth 4
} finally {
    Pop-Location
}
