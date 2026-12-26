#requires -Version 7.5
# Headless gate for the optional BlackEngine-DialogueManager framework package.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '../scripts/guard.ps1')

$wang = Get-Wang
$pkg = (Resolve-Path (Join-Path $PSScriptRoot '../packages/BlackEngine-DialogueManager')).Path
$pkgMarker = $pkg.Replace('\', '/') + '/'
$files = @('src/Lib.wang', 'src/StoryBridge.wang', 'tests/Lib.test.wang', 'tests/StoryBridge.test.wang')
$ownedViolations = 0
$upstreamViolations = 0

foreach ($rel in $files) {
    $path = Join-Path $pkg $rel
    if ($rel -eq 'src/Lib.wang' -or $rel -eq 'tests/Lib.test.wang') {
        # Dependency-free modules must pass strict ownership with a clean exit.
        $null = @(Invoke-BeProcess $wang @('check', '--ownership', $path) -TimeoutSeconds 120)
        continue
    }
    # Bridge modules import upstream packages that still carry ownership violations.
    # Gate on zero diagnostics in our own files and record upstream separately.
    $raw = @(& $wang check --ownership --error-format json $path 2>&1)
    foreach ($line in $raw) {
        $text = if ($line -is [string]) { $line } else { [string]$line }
        if (!$text.StartsWith('{"code"')) { continue }
        $diag = $text | ConvertFrom-Json
        if ($diag.severity -ne 'error') { continue }
        $file = [string]$diag.file
        if ($file.Replace('\', '/').Contains($pkgMarker)) {
            $ownedViolations += 1
            [Console]::Error.WriteLine("OWNED_OWNERSHIP: $($file):$($diag.line): $($diag.message)")
        } else {
            $upstreamViolations += 1
        }
    }
}
if ($ownedViolations -ne 0) { throw "Owned ownership violations: $ownedViolations" }

$vmPassed = 0
$vmSkipped = 0
$vmFailed = 0
$vmTotal = 0
$vmExpected = @{ 'tests/Lib.test.wang' = 11; 'tests/StoryBridge.test.wang' = 4 }
$nativePassed = 0
$nativeFailed = 0
$nativeUnsupported = 0
$nativeFiles = 0

foreach ($rel in @('tests/Lib.test.wang', 'tests/StoryBridge.test.wang')) {
    $path = Join-Path $pkg $rel
    $vmLines = @(Invoke-BeProcess $wang @('test', $path) -TimeoutSeconds 180)
    $vmLine = ($vmLines | Where-Object { $_ -match '^result: (\d+) passed, (\d+) skipped, (\d+) failed, (\d+) total$' } | Select-Object -Last 1)
    if (!$vmLine) { throw "Missing VM summary for $rel" }
    $m = [regex]::Match($vmLine, '^result: (\d+) passed, (\d+) skipped, (\d+) failed, (\d+) total$')
    $p = [int]$m.Groups[1].Value
    $s = [int]$m.Groups[2].Value
    $f = [int]$m.Groups[3].Value
    $t = [int]$m.Groups[4].Value
    if ($f -ne 0 -or $p -ne $vmExpected[$rel] -or $t -ne $p + $s + $f) {
        throw "VM test mismatch for $rel`: $vmLine"
    }
    $vmPassed += $p; $vmSkipped += $s; $vmFailed += $f; $vmTotal += $t

    $nativeLines = @(Invoke-BeProcess $wang @('test', '--native', $path) -TimeoutSeconds 300)
    $nativeLine = ($nativeLines | Where-Object { $_ -match '^native: (\d+) passed, (\d+) failed, (\d+) unsupported, (\d+) file\(s\)$' } | Select-Object -Last 1)
    if (!$nativeLine) { throw "Missing native summary for $rel" }
    $n = [regex]::Match($nativeLine, '^native: (\d+) passed, (\d+) failed, (\d+) unsupported, (\d+) file\(s\)$')
    $np = [int]$n.Groups[1].Value
    $nf = [int]$n.Groups[2].Value
    $nu = [int]$n.Groups[3].Value
    $nk = [int]$n.Groups[4].Value
    if ($nf -ne 0 -or $nu -ne 0 -or $np -ne $vmExpected[$rel] -or $nk -ne 1) {
        throw "Native test mismatch for $rel`: $nativeLine"
    }
    $nativePassed += $np; $nativeFailed += $nf; $nativeUnsupported += $nu; $nativeFiles += $nk
}

$summary = [ordered]@{
    package = 'BlackEngine-DialogueManager'
    ownership = [ordered]@{ files = $files.Count; ownedViolations = $ownedViolations; upstreamViolations = $upstreamViolations }
    vm = [ordered]@{ passed = $vmPassed; skipped = $vmSkipped; failed = $vmFailed; total = $vmTotal }
    native = [ordered]@{ passed = $nativePassed; failed = $nativeFailed; unsupported = $nativeUnsupported; files = $nativeFiles }
    ok = $true
}
ConvertTo-Json -Compress -Depth 4 -InputObject $summary
