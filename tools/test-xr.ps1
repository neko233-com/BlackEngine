#requires -Version 7.5
# Headless gate for the optional BlackEngine-AR-XR pure-Wang plugin.
# Ownership checks on all four Wang files, VM @Test suite, native @Test suite.
# No GUI, no FFI, no device/hardware access.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$pkg = Join-Path $root 'packages/BlackEngine-AR-XR'
$time = [Diagnostics.Stopwatch]::StartNew()

try {
    . (Join-Path $root 'scripts/guard.ps1')
    $wang = Get-Wang
    $sources = @(
        (Join-Path $pkg 'src/Lib.wang'),
        (Join-Path $pkg 'src/PlatformBridge.wang'),
        (Join-Path $pkg 'tests/Lib.test.wang'),
        (Join-Path $pkg 'tests/PlatformBridge.test.wang')
    )
    foreach ($file in $sources) {
        if (![IO.File]::Exists($file)) { throw "Missing AR-XR source: $file" }
    }

    foreach ($file in $sources) {
        $out = (@(Invoke-BeProcess $wang @('check', $file, '--ownership') 90 -SlotWaitSeconds 30) -join "`n")
        if ($out -notmatch 'ownership: ok \(single-owner model\)') {
            throw "Ownership check failed for $file : $out"
        }
    }

    $testsDir = Join-Path $pkg 'tests'
    $vm = (@(Invoke-BeProcess $wang @('test', $testsDir, '-j', '1', '--strict') 300 -SlotWaitSeconds 30) -join "`n")
    if ($vm -notmatch 'result: (\d+) passed, 0 skipped, 0 failed, (\d+) total' -or
        [int]$Matches[1] -ne [int]$Matches[2] -or [int]$Matches[1] -ne 15) {
        throw "AR-XR VM suite incomplete: $vm"
    }
    $vmCount = [int]$Matches[1]

    $native = (@(Invoke-BeProcess $wang @('test', $testsDir, '-j', '1', '--strict', '--native') 600 -SlotWaitSeconds 30) -join "`n")
    if ($native -notmatch 'native: (\d+) passed, 0 failed, 0 unsupported, (\d+) file\(s\)' -or
        [int]$Matches[1] -ne $vmCount -or [int]$Matches[2] -ne 2) {
        throw "AR-XR native suite incomplete: $native"
    }
    $nativeCount = [int]$Matches[1]

    [ordered]@{
        ok = $true; ownership = $sources.Count; vm = $vmCount; native = $nativeCount
        files = 2; elapsedMs = $time.ElapsedMilliseconds
    } | ConvertTo-Json -Compress
} catch {
    [ordered]@{ ok = $false; error = $_.Exception.Message; elapsedMs = $time.ElapsedMilliseconds } | ConvertTo-Json -Compress
    exit 1
}
