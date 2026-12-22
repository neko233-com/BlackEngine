#requires -Version 7.7
# Only invalid directories reach the interactive branch. All valid projects
# are inspected by the shared native command before gui.window is reachable.
param([switch]$RevisionOnly,[switch]$SceneBatch)
if ($RevisionOnly -and $SceneBatch) {throw 'Choose one focused test'}
$ErrorActionPreference='Stop'
if (!$IsMacOS -and !$IsLinux -and !$SceneBatch) {throw 'This probe requires a POSIX development host'}
$engine=[IO.Path]::GetFullPath("$PSScriptRoot/../..")
. "$engine/scripts/guard.ps1"
if (Get-BeInstalledApp 'editor') {throw 'Use a source checkout without an installed bundle'}
$be="$engine/tools/be.ps1"
function Test-InspectRevision($Project,$Game) {
    $scenePath=Join-Path $Project 'assets/main.scene'
    $gamePath=Join-Path $Project 'game.settings.json'
    $before=@((Get-FileHash -LiteralPath $scenePath,$gamePath).Hash)
    $scene=& $be editor inspect $Project scene | ConvertFrom-Json -DateKind String
    $id=[string]$scene.value.nodes[0].id
    if(!$scene.revision -or !$id -or $scene.file -cne 'assets/main.scene'){throw 'Missing scene revision or first node'}
    $stale='0'*64
    $unknown='2147483647'
    if($stale -in $scene.revision,$Game.revision -or $unknown -in $scene.value.nodes.id){throw 'Unexpected template fixture'}
    $cases=@(
        @{name='scene-stale';args=@('scene','--node',$id,'--expect',$stale);exit=3}
        @{name='game-stale';args=@('game','--expect',$stale);exit=3}
        @{name='removed-node-stale';args=@('scene','--node',$unknown,'--expect',$stale);exit=3}
        @{name='scene-current';args=@('scene','--node',$id,'--expect',$scene.revision);exit=0}
        @{name='game-current';args=@('game','--expect',$Game.revision);exit=0}
        @{name='unknown-node-current';args=@('scene','--node',$unknown,'--expect',$scene.revision);exit=2}
    )
    $shell=(Get-Process -Id $PID).Path
    $PSNativeCommandUseErrorActionPreference=$false
    $failures=@()
    foreach($case in $cases){
        $options=$case.args
        $lines=@(& $shell -NoProfile -NonInteractive -File $be editor inspect $Project @options 2>&1)
        $exitCode=$LASTEXITCODE
        $after=@((Get-FileHash -LiteralPath $scenePath,$gamePath).Hash)
        if($after[0] -cne $before[0] -or $after[1] -cne $before[1]){throw "$($case.name) changed project files"}
        if($lines.Count -ne 1){throw "$($case.name) expected one JSON response, got $($lines.Count) lines"}
        $reply=$lines[0]|ConvertFrom-Json -DateKind String
        $matchesReply=switch($case.exit){
            3 {$reply.error -ceq 'Revision conflict'}
            2 {$reply.error -ceq 'Unknown node id'}
            0 {
                if($options[0] -ceq 'scene'){
                    $reply.file -ceq $scene.file -and $reply.revision -ceq $scene.revision -and
                        [string]$reply.value.id -ceq $id -and $reply.value.name -ceq $scene.value.nodes[0].name
                }else{
                    $reply.file -ceq $Game.file -and $reply.revision -ceq $Game.revision -and
                        $reply.value.title -ceq $Game.value.title
                }
            }
        }
        if($exitCode -ne $case.exit -or !$matchesReply){
            $failures+="$($case.name) expected $($case.exit), got $exitCode ($($reply.error))"
        }
    }
    if($failures.Count){throw ($failures -join ' / ')}
    return $cases.Count
}
function Test-BeSceneBatch([string]$Project) {
    $scene=Join-Path $Project 'assets/main.scene'
    $game=Join-Path $Project 'game.settings.json'
    $protected=(Get-FileHash -LiteralPath $game).Hash
    $start=(Get-FileHash -LiteralPath $scene).Hash.ToLowerInvariant()
    $source=[IO.File]::ReadAllText($scene) | ConvertFrom-Json -DateKind String -Depth 32
    $features=& $be editor inspect $Project agent | ConvertFrom-Json
    if ($features.batch.option -cne '--edits' -or $features.batch.maxNodes -ne 64 -or $source.nodes.Count -lt 3) {
        throw 'The preflight did not find the batch capability or scene fixture'
    }
    $a=$source.nodes[0].id
    $b=$source.nodes[1].id
    $entries=@([ordered]@{id=$b;name='收束 光';yaw=12},[ordered]@{id=$a;name='前景 甲';position=@(1,2,3)})
    $payload=ConvertTo-Json -InputObject $entries -Depth 6 -Compress
    $request=@('scene','--expect',$start,'--edits',$payload)
    $preview=& $be editor preview $Project @request | ConvertFrom-Json -DateKind String
    if (!$preview.preview -or !$preview.changed -or $preview.items.Count -ne 2 -or
        $preview.items[0].id -ne $b -or $preview.items[1].id -ne $a -or
        $preview.items[0].after.name -cne '收束 光' -or $preview.items[1].after.name -cne '前景 甲' -or
        $preview.revision -cne $start -or $preview.nextRevision -ceq $start -or
        (Get-FileHash -LiteralPath $scene).Hash -ne $start) {throw 'Batch preview mismatch'}
    $shell=(Get-Process -Id $PID).Path
    $PSNativeCommandUseErrorActionPreference=$false
    $invalid=ConvertTo-Json -InputObject @($entries[0],@{id=$a;scale=@(0,1,1)}) -Depth 6 -Compress
    $failures=@(
        @{data=$invalid;additional=@();code=2}
        @{data=$payload;additional=@('--node',[string]$a);code=2}
        @{data=$payload;additional=@('--name','ignored');code=2}
    )
    foreach ($failure in $failures) {
        $extra=$failure.additional
        $lines=@(& $shell -NoProfile -NonInteractive -File $be editor patch $Project scene --expect $start --edits $failure.data @extra 2>&1)
        if ($LASTEXITCODE -ne $failure.code -or $lines.Count -ne 1 -or !($lines[0]|ConvertFrom-Json).error -or
            (Get-FileHash -LiteralPath $scene).Hash -ne $start) {throw 'Invalid batch altered the source or lost its diagnostic'}
    }
    $applied=& $be editor patch $Project @request | ConvertFrom-Json -DateKind String
    $saved=(Get-FileHash -LiteralPath $scene).Hash.ToLowerInvariant()
    if ($applied.preview -or !$applied.changed -or $applied.revision -cne $start -or
        $applied.nextRevision -cne $preview.nextRevision -or $applied.nextRevision -cne $saved) {throw 'Batch save diverged'}
    $read=& $be editor inspect $Project scene --node $b --expect $saved | ConvertFrom-Json -DateKind String
    if ($read.value.name -cne '收束 光' -or $read.value.yaw -ne 12) {throw 'Saved node mismatch'}
    $stamp=[IO.File]::GetLastWriteTimeUtc($scene)
    $repeat=& $be editor patch $Project scene --expect $saved --edits $payload | ConvertFrom-Json
    if ($repeat.changed -or $repeat.nextRevision -cne $saved -or [IO.File]::GetLastWriteTimeUtc($scene) -ne $stamp) {
        throw 'No-op batch wrote to disk'
    }
    $stale=@(& $shell -NoProfile -NonInteractive -File $be editor patch $Project @request 2>&1)
    if ($LASTEXITCODE -ne 3 -or $stale.Count -ne 1 -or ($stale[0]|ConvertFrom-Json).error -cne 'Revision conflict' -or
        (Get-FileHash -LiteralPath $scene).Hash -ne $saved -or (Get-FileHash -LiteralPath $game).Hash -ne $protected) {
        throw 'Stale batch changed a project file'
    }
    [ordered]@{ok=$true;headless=$true;nodes=$source.nodes.Count;edits=2;revision=$saved;rejected=4;noOpPreserved=$true} | ConvertTo-Json -Compress
}
$run=New-BeRunCache
$previous=$env:BLACKENGINE_PROJECT
try {
    if($SceneBatch){
        $project="$($run.FullName)/三维场景 编辑"
        $null=& "$engine/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $project
        Test-BeSceneBatch $project
        return
    }
    if(!$RevisionOnly){
        $empty=[IO.Directory]::CreateDirectory("$($run.FullName)/空 目录").FullName
        $env:BLACKENGINE_PROJECT=$empty
        $errorMessage=''
        try { & $be editor $empty } catch { $errorMessage=$_.Exception.Message }
        if ($errorMessage -cnotmatch 'A regular BlackEngine project is required') {
            throw "Explicit project did not reach manifest validation. $errorMessage"
        }
        $errorMessage=''
        try { & $be editor } catch { $errorMessage=$_.Exception.Message }
        if ($errorMessage -cnotmatch 'explicit project directory') {
            throw "Implicit project was not rejected. $errorMessage"
        }
    }
    $project="$($run.FullName)/测试工程 和 空格"
    $null=& "$engine/tools/templates.ps1" -Action Create -Id demo2d -ScenePreset gameplay -Project $project
    $settings=Join-Path $project 'game.settings.json'
    $initial=(Get-FileHash -LiteralPath $settings).Hash
    $expected=[IO.File]::ReadAllText($settings)|ConvertFrom-Json
    $result=& $be editor inspect $project game | ConvertFrom-Json
    if($result.file -cne 'game.settings.json' -or !$result.revision -or
       $result.value.title -cne $expected.title -or $result.value.width -ne $expected.width -or
       (Get-FileHash -LiteralPath $settings).Hash -cne $initial){
        throw 'The native editor did not read the selected game settings intact'
    }
    $inspections=Test-InspectRevision $project $result
    if($RevisionOnly){
        [ordered]@{ok=$true;headless=$true;inspections=$inspections;conflictExit=3;validationExit=2;filesUnchanged=$true}|ConvertTo-Json -Compress
        return
    }
    # Exercise the outer pwsh process as an agent would. Both the JSON and
    # the revision-conflict exit code have to survive the native process guard.
    $shell=(Get-Process -Id $PID).Path
    $PSNativeCommandUseErrorActionPreference=$false
    $lines=@(& $shell -NoProfile -NonInteractive -File $be editor preview $project game --expect ('0'*64) --speed 4 2>&1)
    if ($LASTEXITCODE -ne 3 -or $lines.Count -ne 1 -or ($lines[0]|ConvertFrom-Json).error -cne 'Revision conflict') {
        throw "Agent expected one JSON conflict and exit 3, got $LASTEXITCODE with $($lines.Count) line(s)"
    }
    $lines=@(& $shell -NoProfile -NonInteractive -File $be editor preview $project game --expect $result.revision --bogus 4 2>&1)
    if ($LASTEXITCODE -ne 2 -or $lines.Count -ne 1 -or !($lines[0]|ConvertFrom-Json).error) {
        throw "Agent expected one validation error and exit 2, got $LASTEXITCODE with $($lines.Count) line(s)"
    }
    if ((Get-FileHash -LiteralPath $settings).Hash -cne $initial) {throw 'Rejected preview changed settings'}
    [ordered]@{ok=$true;headless=$true;file=$result.file;rejected=4;inspections=$inspections;conflictExit=3;validationExit=2;settingsUnchanged=$true}|ConvertTo-Json -Compress
} finally {
    $env:BLACKENGINE_PROJECT=$previous
    Close-BeRunCache $run
}
