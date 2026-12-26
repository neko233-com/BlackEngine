#requires -Version 7.5
# Headless Editor GUI dock gate for the built-in AI authoring windows.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Push-Location $root
try {
    . ./scripts/guard.ps1
    $w = Get-Wang
    foreach ($src in @('src/editor/AuthoringWindow.wang','src/editor/Studio.wang','src/editor/Panel.wang')) {
        Invoke-BeProcess $w @('check', $src, '--no-ownership') 90 -SlotWaitSeconds 30 | Out-Null
    }
    $suites = @('tests/EditorAuthoringDock.test.wang','tests/Studio.test.wang','tests/Panel.test.wang')
    $vm = 0; $native = 0
    foreach ($suite in $suites) {
        $r = @(Invoke-BeProcess $w @('test', $suite, '--strict', '-j', '1') 180 -SlotWaitSeconds 30) -join "`n"
        $m = [regex]::Match($r, 'result: (\d+) passed, 0 skipped, 0 failed, (\d+) total')
        if (!$m.Success -or $m.Groups[1].Value -cne $m.Groups[2].Value) { throw "Dock VM suite failed: $suite : $r" }
        $vm += [int]$m.Groups[1].Value
        $n = @(Invoke-BeProcess $w @('test', $suite, '--strict', '--native', '-j', '1') 180 -SlotWaitSeconds 30) -join "`n"
        $mn = [regex]::Match($n, 'native: (\d+) passed, 0 failed, 0 unsupported')
        if (!$mn.Success) { throw "Dock native suite failed: $suite : $n" }
        $native += [int]$mn.Groups[1].Value
    }
    [ordered]@{ ok = $true; windows = 5; vm = $vm; native = $native; suites = $suites.Count } |
        ConvertTo-Json -Compress
} finally {
    Pop-Location
}
