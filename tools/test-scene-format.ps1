#requires -Version 7.5
# Focused BE2/BEM3 headless gate: strict ownership, Wang VM/native parity,
# and Web decoder parity. No browser or window.
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
Push-Location $root
try {
    . ./scripts/guard.ps1
    $w = Get-Wang
    . ./scripts/scene-fixtures.ps1
    Initialize-BeSceneFixtures $root
    Invoke-BeProcess $w @("check", "src/core/SceneFormat.wang", "--ownership") 60 -SlotWaitSeconds 30 | Out-Null
    Invoke-BeProcess $w @("check", "src/tools/ConvertBem3.wang", "--ownership") 60 -SlotWaitSeconds 30 | Out-Null
    $vm = @(Invoke-BeProcess $w @("test", "tests/SceneFormat.test.wang", "-j", "1") 180 -SlotWaitSeconds 30) -join "`n"
    $native = @(Invoke-BeProcess $w @("test", "tests/SceneFormat.test.wang", "-j", "1", "--native") 180 -SlotWaitSeconds 30) -join "`n"
    if ($vm -notmatch "result: (\d+) passed, 0 skipped, 0 failed, (\d+) total" -or
        [int]$Matches[1] -ne [int]$Matches[2] -or [int]$Matches[1] -ne 3) { throw "SceneFormat VM suite incomplete: $vm" }
    if ($native -notmatch "native: (\d+) passed, 0 failed, 0 unsupported") { throw "SceneFormat native suite incomplete: $native" }
    $nativeCount = [int]$Matches[1]
    if ($nativeCount -ne 3) { throw "expected 3 native tests, got $nativeCount" }
    $web = @(node --test web/bem3.test.mjs 2>&1) -join "`n"
    if ($web -notmatch "pass (\d+)" -or [int]$Matches[1] -ne 3 -or $web -match "fail [1-9]") {
        throw "Web BEM3 suite incomplete: $web"
    }
    [ordered]@{ ok = $true; interpreter = 3; native = $nativeCount; web = 3; maxTriangles = 1048576; maxBytes = 138674680 } | ConvertTo-Json -Compress
} finally { Pop-Location }
