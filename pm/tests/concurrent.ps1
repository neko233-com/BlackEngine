#requires -Version 7.7
# Exercise the real local PM CLI with four simulated agent identities. No
# model service, browser, build or existing user project is involved.
param([string]$Exe="$PSScriptRoot/../../build/pm/blackengine-PM.exe")
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$guard=(Get-Item -LiteralPath "$PSScriptRoot/../../scripts/guard.ps1").FullName
. $guard
$Exe=(Get-Item -LiteralPath $Exe).FullName
$worker={
    param($binary,$guardFile,$folder,$proposal,$agent,$gate)
    $ErrorActionPreference='Stop'
    Set-StrictMode -Version Latest
    . $guardFile
    $opts=@{FilePath=$binary;ArgumentList=@('--project',$folder,'--json');TimeoutSeconds=20}
    if ($proposal) { $opts.ArgumentList+='--pipe';$opts.InputFile=$proposal }
    $lines=[Collections.Generic.List[string]]::new()
    $code=0
    if ($gate -and !$gate.SignalAndWait(12000)) { throw 'PM writers failed to reach the shared barrier' }
    try { Invoke-BeProcess @opts | ForEach-Object { $lines.Add($_) } }
    catch {
        if ($_.Exception.Message -notmatch 'failed with exit code ([23])$') { throw }
        $code=[int]$Matches[1]
    }
    if ($lines.Count -ne 1) { throw "Expected one JSON reply for $agent, got $($lines.Count)" }
    $reply=ConvertFrom-Json -InputObject $lines[0] -AsHashtable -DateKind String
    if ($reply.ok -ne ($code -eq 0)) { throw "PM response/exit code disagree for $agent" }
    [pscustomobject]@{Agent=$agent;Code=$code;Reply=$reply}
}
function Read-PmState {
    $read=& $worker $Exe $guard $project '' 'reader' $null
    $state=$read.Reply
    $digest=if ([IO.File]::Exists($ledger)) { (Get-FileHash -LiteralPath $ledger -Algorithm SHA256).Hash }
        else { [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([byte[]]::new(0))) }
    if ($read.Code -ne 0 -or $state.schema -cne 'blackengine.production/1' -or $state.revision -ine $digest) {
        throw 'PM snapshot is inconsistent with the on-disk revision'
    }
    return $state
}
function New-PmRequest([string]$Revision,[object[]]$Ops) {
    $file=Join-Path $run.FullName "$([guid]::NewGuid().ToString('N')).jsonl"
    $line=ConvertTo-Json -InputObject @{expect=$Revision;ops=$Ops} -Depth 6 -Compress
    [IO.File]::WriteAllText($file,$line+[char]10,[Text.UTF8Encoding]::new($false))
    return $file
}
function Get-PmOps([string]$Id) {
    $model=if ($Id.StartsWith('A')) { 'model-A' } else { 'model-B' }
    $role=if ($Id.StartsWith('A')) { 'art' } else { 'qa' }
    @{op='put';id=$Id;owner=$Id;role=$role;title="交付 $Id";start='2030-01-01';end='2030-01-02'}
    @{op='detail';id=$Id;key='model';value=$model}
    @{op='history';revisionName="review-$Id";decision="保留 $Id";taskIds=$Id}
}
function Assert-PmRecords($State,[string[]]$Ids) {
    if ($State.tasks.Count -ne $Ids.Count -or $State.history.Count -ne $Ids.Count) {
        throw 'A transaction lost or partially applied a task or history row'
    }
    for ($i=0;$i -lt $Ids.Count;$i++) {
        $id=$Ids[$i]
        $task=$State.tasks[$i]
        $revision=$State.history[$i]
        $expectedModel=if ($id.StartsWith('A')) { 'model-A' } else { 'model-B' }
        if ($task.id -cne $id -or $task.owner -cne $id -or $task.title -cne "交付 $id" -or
            $task.details.model -cne $expectedModel -or $revision.revisionName -cne "review-$id" -or
            $revision.decision -cne "保留 $id" -or $revision.taskIds -cne $id) {
            throw "Modified task or history record for $id"
        }
    }
}
function Invoke-PmRace([string]$Revision,[string[]]$Ids) {
    $gate=[Threading.Barrier]::new(2)
    $jobs=@()
    try {
        foreach ($id in $Ids) {
            $file=New-PmRequest $Revision @(Get-PmOps $id)
            $jobs+=Start-ThreadJob -ScriptBlock $worker -ArgumentList $Exe,$guard,$project,$file,$id,$gate
        }
        $finished=@(Wait-Job -Job $jobs -Timeout 45)
        if ($finished.Count -ne 2) { throw 'PM race timed out' }
        Receive-Job -Job $jobs -ErrorAction Stop
    } finally {
        if ($jobs.Count) {
            Stop-Job -Job $jobs -ErrorAction SilentlyContinue
            Remove-Job -Job $jobs -Force
        }
        $gate.Dispose()
    }
}

$run=New-BeRunCache
try {
    $project=[IO.Directory]::CreateDirectory("$($run.FullName)/并发 PM").FullName
    $ledger="$project/Editor/production.tsv"
    $committed=@()
    $before=Read-PmState
    if ($before.tasks.Count -or $before.history.Count -or [IO.Path]::Exists("$project/Editor")) {
        throw 'The initial snapshot wrote into an empty project'
    }
    # First race creates the document. The second atomically replaces it.
    foreach ($round in 1,2) {
        $pair=@("A$round","B$round")
        $results=@(Invoke-PmRace $before.revision $pair)
        $won=@($results | Where-Object Code -EQ 0)
        $lost=@($results | Where-Object Code -EQ 3)
        if ($won.Count -ne 1 -or $lost.Count -ne 1 -or
            $lost[0].Reply.error -notmatch 'Revision conflict|changed externally') {
            throw "Expected one accepted request and one revision conflict, got $($results | ConvertTo-Json -Depth 10 -Compress)"
        }
        $committed+=$won[0].Agent
        $current=Read-PmState
        Assert-PmRecords $current $committed
        if ($current.revision -ceq $before.revision -or $current.revision -cne $won[0].Reply.revision) {
            throw 'Wrong revision after concurrent writes'
        }
        # Rebase only the losing agent's independent additions after confirming
        # all committed rows and that its ID and history slot remain unused.
        $retryId=$lost[0].Agent
        if ($retryId -cin $committed -or $retryId -cnotin $pair) { throw 'Unsafe retry' }
        $rebased=New-PmRequest $current.revision @(Get-PmOps $retryId)
        $retry=& $worker $Exe $guard $project $rebased $retryId $null
        if ($retry.Code -ne 0 -or $retry.Reply.revision -ceq $current.revision) { throw 'Independent retry failed' }
        $committed+=$retryId
        $before=Read-PmState
        Assert-PmRecords $before $committed
        if ($before.revision -cne $retry.Reply.revision) { throw 'Retry revision did not persist' }
        "PASS PM race $round winner=$($won[0].Agent) conflict=$retryId retry=ok"
    }
    # Even with the latest revision, a duplicate history name must reject
    # the entire transaction, including a preceding otherwise-valid update.
    $first=$committed[0]
    $bad=New-PmRequest $before.revision @(
        @{op='put';id=$first;title='unexpected replacement'}
        @{op='history';revisionName="review-$first";decision='rewrite';taskIds=$committed[-1]}
    )
    $denied=& $worker $Exe $guard $project $bad 'duplicate-history' $null
    if ($denied.Code -ne 2 -or $denied.Reply.error -notmatch 'history|duplicate revision') {
        throw 'Duplicate history was not explicitly rejected'
    }
    $final=Read-PmState
    Assert-PmRecords $final $committed
    if ($before.revision -cne $final.revision -or @(Get-ChildItem -LiteralPath "$project/Editor" -Force).Count -ne 1) {
        throw 'Rejected history transaction changed the ledger or left a temporary file'
    }
    'PASS PM concurrency models=2 agents=4 races=2 conflicts=2 retries=2 history=4 rollback=ok'
} finally { Close-BeRunCache $run }
