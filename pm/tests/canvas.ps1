#requires -Version 7.7
# Extend the checked-in cases in a disposable board only. The intentional
# mismatch still belongs solely to menu/select.
param([switch]$Mismatch,[switch]$CanvasGpu,[switch]$InvalidSteps)
if($InvalidSteps -and $Mismatch){throw 'Run one negative case set at a time'}
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=(Get-Item -LiteralPath "$PSScriptRoot/../..").FullName
. "$root/scripts/guard.ps1"
. "$root/editor/tools/canvas-plan.ps1"
foreach($line in 'expect	parent	-1','expect	parent	0','expect	parent	254','expect	sibling	0','expect	sibling	255'){
    if(!(Test-CanvasInstruction $line)){throw "Rejected valid layer assertion $line"}
}
foreach($line in 'expect	parent	-2','expect	parent	255','expect	parent	01','expect	parent	-0',
    'expect	sibling	-1','expect	sibling	256','expect	sibling	+1','expect	sibling	1.0',
    'expect	sibling	 0','expect	parent	5	6','click	earlier	1','click	save','click	delete'){
    if(Test-CanvasInstruction $line){throw "Accepted invalid canvas instruction $line"}
}
$lease=New-BeRunCache
try{
    $project=$lease.FullName
    $dir=[IO.Directory]::CreateDirectory("$project/Editor").FullName
    $output="$root/build/canvas-plan-$([guid]::NewGuid().ToString('N'))"
    $asset="$root/examples/preview/Station.canvas"
    $example="$root/pm/examples/station.steps.tsv"
    $steps="$project/order.steps.tsv"
    # This branch has a text child. Verify its new parent after moving the
    # button, then move a freshly appended child across unrelated rows.
    $order=@'
case	menu	order
click	row:9
expect	parent	-1
expect	sibling	9
click	earlier
click	no
expect	sibling	9
expect	undo	0
click	earlier
click	yes
expect	selected	8
expect	sibling	8
expect	kind	button
expect	undo	1
click	row:10
expect	label	ACTIVATE  BEACON
expect	parent	8
expect	sibling	0
click	row:8
click	later
expect	selected	9
expect	sibling	9
expect	undo	2
click	child
click	panel
expect	selected	18
expect	parent	9
expect	sibling	1
click	earlier
expect	selected	10
expect	sibling	0
expect	parent	9
click	undo
expect	selected	18
expect	sibling	1
click	redo
expect	kind	panel
expect	sibling	0
expect	parent	9
expect	undo	4
'@
    $original=[IO.File]::ReadAllText($example).TrimEnd([char]13,[char]10)
    if($InvalidSteps){
        $original=@'
case	menu	select
tap	0	0
expect	selected	10
case	menu	edit
type	NO FIELD
expect	label	NO FIELD
'@
        $order=@'
case	menu	order
click	row:9
expect	sibling	8
'@
    }
    [IO.File]::WriteAllText($steps,$original+[char]10+$order)
    $version=Get-CanvasDigest ([Text.Encoding]::ASCII.GetBytes((Get-CanvasDigest ([IO.File]::ReadAllBytes($asset)))+(Get-CanvasDigest ([IO.File]::ReadAllBytes($steps)))))
    $board="BEPROD1`ntask`tmenu`tdesign`tAda`tMain Menu`t2026-01-01`t2026-01-02`tdoing`t`t`ndetail`tmenu`tprogress`t42"
    [IO.File]::WriteAllText("$dir/production.tsv",$board)
    $hash=if($Mismatch){'1'}else{'6940184152721403'}
    [IO.File]::WriteAllText("$dir/acceptance.tsv","BEACCEPT1`t$version`ncase`tui`tmenu`tselect`t$hash`ncase`tui`tmenu`tedit`t-`ncase`tui`tmenu`torder`t-")
    "Canvas evidence $output"
    $before=(Get-FileHash -LiteralPath $asset).Hash
    try {
        & "$root/editor/tools/test-editor-contract.ps1" -PlanProject $project -PlanGroup ui -CanvasAsset $asset -CanvasSteps $steps -TraceDir $output -CanvasGpu:$CanvasGpu
        if($Mismatch -or $InvalidSteps){throw 'Expected a failed group'}
    } catch {
        if((!$Mismatch -and !$InvalidSteps) -or $_.Exception.Message -notlike 'Canvas acceptance failed*'){throw}
    }
    $status=Get-Content -LiteralPath "$output/acceptance.json" -Raw | ConvertFrom-Json
    $expectedPassed=if($InvalidSteps){0}elseif($Mismatch){2}else{3}
    if($status.ready -ne ($expectedPassed -eq 3) -or $status.pending.Count -or
        $status.passed.Count -ne $expectedPassed -or $status.failed.Count -ne (3-$expectedPassed) -or
        ($Mismatch -and ($status.failed.Count -ne 1 -or $status.failed[0].case -cne 'select' -or $status.failed[0].reason -cne 'frame_mismatch'))){
        throw 'Wrong group verdict'
    }
    if((Get-FileHash -LiteralPath $asset).Hash -cne $before -or [IO.File]::ReadAllText("$dir/production.tsv") -cne $board){
        throw 'Canvas test changed project data'
    }
    foreach($index in 1,2,3){
        $detail=Get-Content -LiteralPath "$output/case-$index.json" -Raw | ConvertFrom-Json
        if($detail.imageSHA256 -cne (Get-FileHash -LiteralPath "$output/case-$index.png").Hash){throw 'Screenshot changed'}
        if($InvalidSteps){
            $reason=@('outside_board','no_input_focus','expectation_failed')[$index-1]
            $step=@(1,1,2)[$index-1]
            if($detail.state.failedStep -ne $step -or $detail.state.reason -cne $reason -or
                ($index -eq 3 -and $detail.state.observed -cne '9')){throw "Lost failure details for case $index"}
            continue
        }
        if($detail.state.failedStep -or $detail.state.checks -lt 3){
            throw 'Unverified case evidence'
        }
        if($index -eq 3 -and ($detail.case -cne 'order' -or $detail.state.confirm -or
            $detail.state.selected -ne 10 -or $detail.state.parent -ne 9 -or $detail.state.sibling -ne 0 -or
            $detail.state.undo -ne 4 -or $detail.state.layers -ne 19 -or !$detail.state.dirty)){
            throw 'Unverified sibling and parent after reordering and redo'
        }
    }
    'PASS canvas plan and visual evidence'
}finally{Close-BeRunCache $lease}
