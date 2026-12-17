#requires -Version 7.7
param([string]$ExportDir,[switch]$OfflineUI)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/../../scripts/guard.ps1"
$bin=(Get-Item "$PSScriptRoot/../../build/pm/blackengine-PM.exe").FullName
$lease=New-BeRunCache
try {
    $dir=[IO.Directory]::CreateDirectory("$($lease.FullName)/白昼港").FullName
    $inputPath="$($lease.FullName)/commands.jsonl"
    $base=@('--project',$dir)
    function Invoke-PmBatch([string]$batch,[int]$expected=0){
        [IO.File]::WriteAllText($inputPath,$batch)
        $lines=[Collections.Generic.List[string]]::new()
        $exitCode=0
        try {
            Invoke-BeProcess $bin ($base+@('--pipe','--json')) 25 -InputFile $inputPath |
                ForEach-Object {$lines.Add($_)}
        } catch {
            if($_.Exception.Message -notmatch 'failed with exit code ([23])$'){throw}
            $exitCode=[int]$Matches[1]
        }
        if($exitCode -ne $expected){throw "Expected $expected, got $exitCode : $($lines[-1].Substring(0,[Math]::Min(190,$lines[-1].Length)))"}
        $lines|ConvertFrom-Json
    }
    $request=Get-Content "$PSScriptRoot/../examples/harbor.json" -Raw|ConvertFrom-Json
    $json=$request|ConvertTo-Json -Compress -Depth 8
    $board=Invoke-PmBatch $json
    if(!$board.ok -or $board.taskCount -ne 12 -or $board.assetCount -ne 2 -or $board.backend -or $board.flows.Count -ne 2 -or
        $board.history.Count -ne 2 -or $board.tasks[4].details.effect -notlike '潮声*'){throw 'Incomplete project'}
    if(!$board.economy.balanced -or $board.economy.resourceCount -ne 1 -or
        $board.coordination.scopeConflictCount -ne 1 -or $board.coordination.impactCount -ne 2){throw 'Unexpected agent diagnostics'}
    $update=@{expect=$board.revision;ops=@(@{op='backend';value='off'})}|ConvertTo-Json -Depth 5 -Compress
    $two=@(Invoke-PmBatch "$update`r`n$update`r`n")
    if($two.Count -ne 2 -or $two[1].revision -ne $board.revision){throw 'JSONL replies missing or out of order'}
    # Agent queries must also work from a folder with no HTML template or skills.
    $agent="$($lease.FullName)/agent.exe"
    Copy-Item -LiteralPath $bin -Destination $agent
    $small=Invoke-BeProcess $agent ($base+@('--agent')) 20
    $summary=$small|ConvertFrom-Json
    if($summary.revision -ne $board.revision -or $summary.taskCount -ne 12 -or $summary.PSObject.Properties.Name.Count -ne 7){throw 'Unexpected agent summary'}
    $poll=Invoke-BeProcess $agent ($base+@('--agent','--section','coordination','--since',$summary.revision)) 20
    $short=$poll|ConvertFrom-Json
    if(!$short.unchanged -or $short.PSObject.Properties.Name.Count -ne 2){throw 'Unchanged poll expanded the payload'}
    $changed=Invoke-BeProcess $agent ($base+@('--agent','--section','history','--since',$request.expect,'--limit','1')) 20|ConvertFrom-Json
    if($changed.total -ne 2 -or $changed.rows.Count -ne 1){throw 'Changed poll missed an update'}
    $tasks=Invoke-BeProcess $agent ($base+@('--agent','--owner','Atlas','--limit','1')) 20|ConvertFrom-Json
    if($tasks.total -ne 1 -or $tasks.rows[0].id -ne 't3' -or 'details' -in $tasks.rows[0].PSObject.Properties.Name){throw 'Unexpected agent filter'}
    $task=Invoke-BeProcess $agent ($base+@('--agent','--id','t5')) 20|ConvertFrom-Json
    if($task.rows[0].details.effect -notlike '潮声*'){throw 'Missing handoff'}
    $fullPage=Invoke-BeProcess $agent ($base+@('--agent','--section','tasks')) 20
    $cols=@('--agent','--fields','id,status')
    $result=Invoke-BeProcess $agent ($base+$cols) 20
    $page=$result|ConvertFrom-Json
    $whole=$fullPage|ConvertFrom-Json
    if($page.total -ne 12 -or $page.rows.Count -ne 12 -or $page.revision -cne $summary.revision){throw 'Lost task metadata'}
    for($i=0;$i -lt 12;$i++){
        $row=$page.rows[$i]
        if($row.PSObject.Properties.Name.Count -ne 2 -or $row.id -cne $whole.rows[$i].id -or
            $row.status -cne $whole.rows[$i].status){throw 'Wrong projected fields or task order'}
    }
    "Task list $([Text.Encoding]::UTF8.GetByteCount($fullPage)) bytes, id/status $([Text.Encoding]::UTF8.GetByteCount($result)) bytes"
    $detail=Invoke-BeProcess $agent ($base+@('--agent','--fields','details','--offset','4','--limit','1')) 20|ConvertFrom-Json
    if($detail.rows[0].details.effect -notlike '潮声*' -or $detail.rows[0].PSObject.Properties.Name -cne 'details'){throw 'Projection leaked other fields'}
    $poll=Invoke-BeProcess $agent ($base+$cols+@('--since',$summary.revision)) 20|ConvertFrom-Json
    if(!$poll.unchanged){throw 'Field projection missed cached revision'}
    foreach($bad in @(@('--agent','--fields','id,id','--since',$summary.revision),
                     @('--agent','--fields','id','--section','history'),@('--json','--fields','status'),
                     @('--pipe','--fields','title'))){
        try {
            $null=Invoke-BeProcess $agent ($base+$bad) 20 -InputFile $inputPath
            throw "Invalid fields accepted $bad"
        } catch {if($_.Exception.Message -notmatch 'failed with exit code 2$'){throw}}
    }
    $null=Invoke-BeProcess $agent ($base+@('--agent','--section','coordination')) 20|ConvertFrom-Json
    [IO.File]::WriteAllText($inputPath,$update)
    $reply=Invoke-BeProcess $agent ($base+@('--pipe')) 20 -InputFile $inputPath
    if($reply -ne $small){throw 'Pipe must return only the minimal write receipt by default'}
    "Agent summary $([Text.Encoding]::UTF8.GetByteCount($small)) bytes, full report $([Text.Encoding]::UTF8.GetByteCount(($board|ConvertTo-Json -Compress -Depth 20))) bytes"
    $stale=Invoke-PmBatch $json 3
    if($stale.error -ne 'Revision conflict'){throw 'Unexpected revision failure'}
    $payload=@{expect=$board.revision;ops=@(@{op='backend';value='on'},@{op='detail';id='t1';key='progress';value='101'})}
    $invalid=$payload|ConvertTo-Json -Depth 5 -Compress
    $diagnostics=@(Invoke-PmBatch "$update`n$invalid`n$update" 2)
    if($diagnostics.Count -ne 2 -or $diagnostics[1].request -ne 2 -or
       $diagnostics[1].error -notlike 'Operation 2*'){throw 'Missing request or operation location'}
    $null=Invoke-PmBatch '' 2
    $r=Invoke-BeProcess $bin ($base+@('--json')) 20|ConvertFrom-Json
    if($r.revision -ne $board.revision -or $r.backend){throw 'Failed edit leaked to disk'}
    if(!$ExportDir){$ExportDir=$lease.FullName}
    [void][IO.Directory]::CreateDirectory($ExportDir)
    foreach($key in 'harbor.html','static.html','harbor.json'){
        $args2=$base+@('--out',"$ExportDir/$key")
        if($key -eq 'harbor.json'){$args2+='--json'}
        if($key -eq 'static.html'){$args2+='--static'}
        Invoke-BeProcess $bin $args2 20
        $raw=[IO.File]::ReadAllText("$ExportDir/$key")
        if(!$raw.Contains('潮声') -or !$raw.Contains('首发聚焦') -or !$raw.Contains('背包')){throw "Missing handoff data in $key"}
        if(($key -eq 'harbor.html') -ne $raw.Contains('<script')){throw "Unexpected scripts in $key"}
    }
    foreach($pair in @(@('audio','html','潮声'),@('design','md','exploration.md'))){
        $target="$ExportDir/$($pair[0]).$($pair[1])"
        $options=$base+@('--role',$pair[0],'--out',$target)
        if($pair[1] -eq 'md'){$options+='--markdown'}
        Invoke-BeProcess $bin $options 20
        $raw=[IO.File]::ReadAllText($target)
        if(!$raw.Contains($pair[2]) -or $raw.Contains('排行榜') -or $raw.Contains('<script')){throw 'Role report leaked other roles or missed delivery'}
    }
    if($OfflineUI){
        $patch="$($lease.FullName)/changes.jsonl"
        Invoke-BeProcess (Get-Command node.exe).Source @("$PSScriptRoot/ui.mjs",$ExportDir,$patch) 90
        $check=Invoke-BeProcess $agent ($base+@('--pipe','--dry-run')) 20 -InputFile $patch | ConvertFrom-Json
        $disk=Invoke-BeProcess $agent ($base+@('--agent')) 20 | ConvertFrom-Json
        if(!$check.dryRun -or $check.taskCount -ne 13 -or $disk.revision -ne $board.revision -or
            $check.revision -ne $board.revision -or $check.nextRevision -eq $board.revision){throw 'Dry run changed disk or gave an invalid forecast'}
        $saved=Invoke-BeProcess $agent ($base+@('--pipe')) 20 -InputFile $patch | ConvertFrom-Json
        if($saved.revision -ne $check.nextRevision -or $saved.historyCount -ne 3){throw 'Web patch did not round trip'}
        $audit=Invoke-BeProcess $agent ($base+@('--agent','--section','economy')) 20 | ConvertFrom-Json
        if($audit.balanced -or $audit.resources[0].delta -ne 2){throw 'Web and native economy differ'}
        $payload.expect=$saved.revision
        'PASS browser patch, native forecast, commit and independent economy audit'
    }
    $payload.ops=@(@{op='detail';id='t1';key='notes';value='</script><img src=x onerror=alert(1)>'})
    $inline=$payload|ConvertTo-Json -Depth 5 -Compress
    $null=Invoke-PmBatch $inline
    $output=(Invoke-BeProcess $bin $base 25) -join [Environment]::NewLine
    if($output.Contains('<img src=x') -or !$output.Contains('id=''seed''')){throw 'Unsafe HTML seed or incorrect default output'}
    'PASS PM native CLI, 12 roles, 2 revisions, rollback, stale writer, empty pipe, HTML escaping, 5 exports and JSONL'
}finally{Close-BeRunCache $lease}
