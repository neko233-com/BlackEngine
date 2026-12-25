#requires -Version 7.5
# Headless BlackEngine-TeamVoice gate: ownership checks, VM + native @Test suites,
# and VM/AOT parity on the deterministic headless harness. No GUI or audio device.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$pkg = [IO.Path]::GetFullPath((Join-Path $root '../BlackEngine-TeamVoice'))
$time = [Diagnostics.Stopwatch]::StartNew()

if (!(Test-Path -LiteralPath (Join-Path $pkg 'src/Lib.wang') -PathType Leaf)) {
    [ordered]@{ ok = $false; error = 'missing_sibling_repo:SDK_TEAMVOICE:BlackEngine-TeamVoice; run be sdk ensure SDK_TEAMVOICE' } | ConvertTo-Json -Compress
    exit 1
}
try {
    . (Join-Path $root 'scripts/guard.ps1')
    $wang = Get-Wang
    $sources = @(Get-ChildItem -LiteralPath (Join-Path $pkg 'src') -Filter '*.wang' -File | ForEach-Object FullName)
    $suites = @(Get-ChildItem -LiteralPath (Join-Path $pkg 'tests') -Filter '*.test.wang' -File | ForEach-Object FullName)
    $harness = Join-Path $pkg 'tests/Harness.wang'
    if ($sources.Count -lt 5 -or $suites.Count -lt 5 -or ![IO.File]::Exists($harness)) {
        throw 'Incomplete BlackEngine-TeamVoice package'
    }

    foreach ($file in ($sources + $suites + @($harness))) {
        $null = Invoke-BeProcess $wang @('check', $file, '--ownership') 90 -SlotWaitSeconds 30
    }
    $checks = $sources.Count + $suites.Count + 1

    $vm = (@(Invoke-BeProcess $wang @('test', (Join-Path $pkg 'tests'), '-j', '1') 300 -SlotWaitSeconds 30) -join "`n")
    if ($vm -notmatch 'result: (\d+) passed, 0 skipped, 0 failed, (\d+) total' -or
        [int]$Matches[1] -ne [int]$Matches[2] -or [int]$Matches[1] -ne 14) {
        throw "TeamVoice VM suite incomplete: $vm"
    }
    $vmCount = [int]$Matches[1]

    $native = (@(Invoke-BeProcess $wang @('test', (Join-Path $pkg 'tests'), '-j', '1', '--strict', '--native') 600 -SlotWaitSeconds 30) -join "`n")
    if ($native -notmatch 'native: (\d+) passed, 0 failed, 0 unsupported' -or [int]$Matches[1] -ne $vmCount) {
        throw "TeamVoice native suite incomplete: $native"
    }
    $nativeCount = [int]$Matches[1]

    $run = New-BeRunCache
    try {
        $build = Invoke-BeBuildBin -Wang $wang -Entry $harness -OutDir (Join-Path $run.FullName 'bin') `
            -ExtraArgs @('--backend', 'native', '--no-plugins') -TimeoutSeconds 300 `
            -SlotWaitSeconds 30 -Root $pkg
        $vmLine = ((@(Invoke-BeProcess $wang @('run', $harness) 120 -SlotWaitSeconds 30) -join "`n").Trim())
        $nativeLine = ((@(Invoke-BeProcess $build.Exe.FullName @() 60 -SlotWaitSeconds 30) -join "`n").Trim())
        if ($vmLine -cne $nativeLine -or $vmLine -cnotmatch '^teamvoice ok digest=\d+ played=\d+ out=\d+ in=\d+ events=\d+$') {
            throw "TeamVoice harness parity failed: vm=$vmLine native=$nativeLine"
        }
    } finally { Close-BeRunCache $run }

    [ordered]@{
        ok = $true; ownership = $checks; vm = $vmCount; native = $nativeCount
        harness = $vmLine; elapsedMs = $time.ElapsedMilliseconds
    } | ConvertTo-Json -Compress
} catch {
    [ordered]@{ ok = $false; error = $_.Exception.Message; elapsedMs = $time.ElapsedMilliseconds } | ConvertTo-Json -Compress
    exit 1
}
