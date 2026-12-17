#requires -Version 7.7
# Synthetic protocol fixtures only. No project test runner or GUI is launched.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/../../scripts/guard.ps1"
$bin = (Get-Item -LiteralPath "$PSScriptRoot/../../build/pm/blackengine-PM.exe").FullName
$lease = New-BeRunCache
try {
    $root = $lease.FullName
    $editor = [IO.Directory]::CreateDirectory((Join-Path $root 'Editor')).FullName
    $board = Join-Path $editor 'production.tsv'
    $plan = Join-Path $editor 'acceptance.tsv'
    $results = Join-Path $root 'external.tsv'
    $base = @('--project',$root,'--agent','--section','acceptance')
    $source = "BEPROD1`ntask`tmenu`tdesign`tAda`tMain Menu`t2026-01-01`t2026-01-02`tdoing`t`t`ndetail`tmenu`tprogress`t42"
    [IO.File]::WriteAllText($board,$source)
    $cases = "BEACCEPT1`t1.0`r`ncase`tui`tmenu`ttitle`t-9123456789012345678`r`ncase`tflow`tmenu`tstart`t-`r`n"
    [IO.File]::WriteAllText($plan,$cases)
    $pending = Invoke-BeProcess $bin $base 20 | ConvertFrom-Json
    if (!$pending.ok -or $pending.ready -or $pending.allReady -or $pending.pending.Count -ne 2) {
        throw 'Acceptance plan did not require both cases'
    }
    $revision = (Get-FileHash -LiteralPath $board -Algorithm SHA256).Hash.ToLowerInvariant()
    $digest = (Get-FileHash -LiteralPath $plan -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($pending.revision -cne $revision -or $pending.planRevision -cne $digest) {
        throw 'Acceptance hashes do not match the source bytes'
    }

    $payload = "BECHECK1`t1.0`t$revision`t$digest`nresult`tui`tmenu`ttitle`tpass`t-9123456789012345678`tshots/title.png"
    [IO.File]::WriteAllText($results,$payload)
    $check = $base + @('--results',$results)
    $partial = Invoke-BeProcess $bin ($check + @('--group','ui')) 20 | ConvertFrom-Json
    if (!$partial.ready -or $partial.allReady -or $partial.passed.Count -ne 1 -or
        $partial.passed[0].frame_hash -isnot [string] -or $partial.passed[0].frame_hash -cne '-9123456789012345678') {
        throw 'Partial coverage or signed frame digest lost'
    }
    $payload += "`nresult`tflow`tmenu`tstart`tpass`t-`tlogs/flow.json"
    [IO.File]::WriteAllText($results,$payload)
    $complete = Invoke-BeProcess $bin $check 20 | ConvertFrom-Json
    if (!$complete.allReady -or !$complete.ready -or $complete.passed.Count -ne 2) {
        throw 'Complete fixture did not reconcile'
    }
    if ([IO.File]::ReadAllText($board) -cne $source -or [IO.File]::ReadAllText($plan) -cne $cases -or
        [IO.File]::ReadAllText($results) -cne $payload) {
        throw 'Read-only report changed its inputs'
    }
    [IO.File]::WriteAllText($board,$source.Replace('Main Menu','New Menu'))
    $stale = Invoke-BeProcess $bin $check 20 | ConvertFrom-Json
    if ($stale.ready -or $stale.stale -cne 'revision' -or $stale.pending.Count -ne 2 -or $stale.passed.Count) {
        throw 'Old results survived a task change'
    }
    foreach ($option in '--pipe','--since','--fields','--limit','--group') {
        $argv = $base + @($option)
        if ($option -eq '--since') { $argv += $revision }
        if ($option -eq '--fields') { $argv += 'id' }
        if ($option -eq '--limit') { $argv += '1' }
        if ($option -eq '--group') { $argv += 'unused' }
        try {
            Invoke-BeProcess $bin $argv 20 -InputFile $results | Out-Null
            throw "Unexpected acceptance option allowed $option"
        } catch {
            if ($_.Exception.Message -notmatch 'failed with exit code 2$') { throw }
        }
    }
    'ok acceptance CLI - snapshot binding, group coverage, exact int64 references and read-only rejection'
} finally {
    Close-BeRunCache $lease
}
