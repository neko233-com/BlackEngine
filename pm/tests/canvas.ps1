#requires -Version 7.7
# Extend the checked-in cases in a disposable board only. The intentional
# mismatch still belongs solely to menu/select.
param([switch]$Mismatch,[switch]$CanvasGpu,[switch]$InvalidSteps,[switch]$Bindings,[switch]$Signal)
if($Signal -and ($InvalidSteps -or $Mismatch -or $Bindings)){throw 'Signal uses its own reference frame'}
if($InvalidSteps -and $Mismatch){throw 'Run one negative case set at a time'}
if($Bindings -and ($Mismatch -or $InvalidSteps)){throw 'Bindings is a separate positive case'}
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=(Get-Item -LiteralPath "$PSScriptRoot/../..").FullName
. "$root/scripts/guard.ps1"
. "$root/editor/tools/canvas-plan.ps1"
foreach($line in 'expect	parent	-1','expect	parent	0','expect	parent	254','expect	sibling	0','expect	sibling	255',
    'click	uid:2147483646','expect	uid	1','expect	parentUid	0','expect	particles	1024',
    'seek	2147483647','expect	rgb:767,511	ABCDEF','expect	dx	-4096','expect	dy	4096','expect	tick	2147483647','expect	batches	0'){
    if(!(Test-CanvasInstruction $line)){throw "Rejected valid layer assertion $line"}
}
foreach($line in 'expect	parent	-2','expect	parent	255','expect	parent	01','expect	parent	-0',
    'expect	sibling	-1','expect	sibling	256','expect	sibling	+1','expect	sibling	1.0',
    'expect	sibling	 0','expect	parent	5	6','click	earlier	1','click	save','click	delete',
    'click	play','click	upgrade','click	uid:0','click	uid:-1','click	uid:01','click	uid:2147483647',
    'click	field:blend','expect	uid	0','expect	parentUid	-1','expect	parentUid	2147483647',
    'expect	tick	2147483648','expect	particles	1025','expect	blend	Add','expect	count	0',
    'expect	size	33','expect	alpha	256','expect	dx	-0','expect	dy	-4097','expect	batches	01',
    'seek	-1','seek	01','seek	2147483648','expect	rgb:768,0	000000','expect	rgb:0,512	000000',
    'expect	rgb:0,1	AABB','expect	rgb:0,0	AAZZFF','expect	seed	10000','expect	period	1','expect	period	3601'){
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
case	menu	outside
expect	rgb:320,0	000000
case	menu	color
expect	rgb:0,0	000000
case	menu	legacy
seek	17
expect	tick	17
'@
    }
    if($Signal){
        $asset="$root/examples/preview/Signal.canvas"
        [IO.File]::Copy("$root/pm/examples/signal.steps.tsv",$steps,$false)
    }elseif($Bindings){
        # Only the temporary artwork changes. Keep parents positional while
        # assigning stable UIDs 1..18 to the original Station elements.
        $rows=[IO.File]::ReadAllLines($asset)
        if($rows.Count -ne 19 -or !$rows[0].StartsWith("BECANVAS1`t")){throw 'Expected the 18-layer Station fixture'}
        $rows[0]=$rows[0].Replace('BECANVAS1','BECANVAS2')+"`t19"
        for($i=1;$i -lt $rows.Count;$i++){$rows[$i]+="`t$i"}
        $asset="$project/Station.canvas"
        [IO.File]::WriteAllLines($asset,$rows)
        # Alpha combines with the Station batch. Additive at the end uses
        # two batches. Moving it before the final text splits that run.
        $instructions=@'
case	menu	bindings
click	uid:11
expect	parentUid	10
expect	uid	11
click	uid:10
click	earlier
expect	selected	8
click	uid:11
expect	parent	8
expect	parentUid	10
click	particles
expect	kind	particles
expect	selected	18
expect	uid	19
expect	parentUid	0
expect	particles	24
expect	blend	add
expect	batches	2
click	blend
expect	blend	alpha
expect	batches	1
click	field:count
type	32
expect	count	32
click	field:size
type	6
expect	size	6
click	field:alpha
type	184
expect	alpha	184
click	field:dx
type	-14
expect	dx	-14
click	field:dy
type	-16
expect	dy	-16
click	field:period
type	72
expect	period	72
click	field:seed
type	79
expect	seed	79
click	blend
click	earlier
click	uid:18
expect	selected	18
click	uid:19
expect	selected	17
expect	uid	19
expect	parentUid	0
expect	blend	add
click	next
click	next
expect	tick	2
click	prev
expect	tick	1
click	rewind
expect	tick	0
click	next
expect	tick	1
expect	particles	32
expect	batches	3
'@
        [IO.File]::WriteAllText($steps,$instructions)
    }else{
        [IO.File]::WriteAllText($steps,$original+[char]10+$order)
    }
    $version=Get-CanvasDigest ([Text.Encoding]::ASCII.GetBytes((Get-CanvasDigest ([IO.File]::ReadAllBytes($asset)))+(Get-CanvasDigest ([IO.File]::ReadAllBytes($steps)))))
    $board="BEPROD1`ntask`tmenu`tdesign`tAda`tMain Menu`t2026-01-01`t2026-01-02`tdoing`t`t`ndetail`tmenu`tprogress`t42"
    [IO.File]::WriteAllText("$dir/production.tsv",$board)
    $hash=if($Mismatch){'1'}else{'6940184152721403'}
    $cases=if($Signal){"case`tui`tmenu`tlaunch`t-3127636416732124"}elseif($Bindings){"case`tui`tmenu`tbindings`t-"}else{"case`tui`tmenu`tselect`t$hash`ncase`tui`tmenu`tedit`t-`ncase`tui`tmenu`torder`t-"}
    if($InvalidSteps){$cases+="`ncase`tui`tmenu`toutside`t-`ncase`tui`tmenu`tcolor`t-`ncase`tui`tmenu`tlegacy`t-"}
    [IO.File]::WriteAllText("$dir/acceptance.tsv","BEACCEPT1`t$version`n$cases")
    "Canvas evidence $output"
    $before=(Get-FileHash -LiteralPath $asset).Hash
    try {
        & "$root/editor/tools/test-editor-contract.ps1" -PlanProject $project -PlanGroup ui -CanvasAsset $asset -CanvasSteps $steps -TraceDir $output -CanvasGpu:$CanvasGpu
        if($Mismatch -or $InvalidSteps){throw 'Expected a failed group'}
    } catch {
        if((!$Mismatch -and !$InvalidSteps) -or $_.Exception.Message -notlike 'Canvas acceptance failed*'){throw}
    }
    $status=Get-Content -LiteralPath "$output/acceptance.json" -Raw | ConvertFrom-Json
    $total=if($Bindings -or $Signal){1}elseif($InvalidSteps){6}else{3}
    $expectedPassed=if($InvalidSteps){0}elseif($Mismatch){2}else{$total}
    if($status.ready -ne ($expectedPassed -eq $total) -or $status.pending.Count -or
        $status.passed.Count -ne $expectedPassed -or $status.failed.Count -ne ($total-$expectedPassed) -or
        ($Mismatch -and ($status.failed.Count -ne 1 -or $status.failed[0].case -cne 'select' -or $status.failed[0].reason -cne 'frame_mismatch'))){
        throw 'Wrong group verdict'
    }
    if((Get-FileHash -LiteralPath $asset).Hash -cne $before -or [IO.File]::ReadAllText("$dir/production.tsv") -cne $board){
        throw 'Canvas test changed project data'
    }
    foreach($index in 1..$total){
        $detail=Get-Content -LiteralPath "$output/case-$index.json" -Raw | ConvertFrom-Json
        if($detail.imageSHA256 -cne (Get-FileHash -LiteralPath "$output/case-$index.png").Hash){throw 'Screenshot changed'}
        if($InvalidSteps){
            $reason=@('outside_board','no_input_focus','expectation_failed','outside_texture','expectation_failed','seek_unavailable')[$index-1]
            $step=@(1,1,2,1,1,1)[$index-1]
            if($index -eq 5 -and ($detail.state.observed -cne '21314A' -or $detail.state.samples.Count -ne 1 -or
               $detail.state.samples[0].rgb -cne '21314A')){throw 'Lost observed pixel on failed assertion'}
            if($detail.state.failedStep -ne $step -or $detail.state.reason -cne $reason -or
                ($index -eq 3 -and $detail.state.observed -cne '9')){throw "Lost failure details for case $index"}
            continue
        }
        if($detail.state.failedStep -or $detail.state.checks -lt 3){
            throw 'Unverified case evidence'
        }
        if($Signal){
            $state=$detail.state
            if($detail.asset -cne 'Signal.canvas' -or $state.asset -cne 'assets/Signal.canvas' -or $detail.assetSha256 -cne $before.ToLowerInvariant() -or
               $detail.case -cne 'launch' -or $state.uid -ne 7001 -or $state.tick -ne 17 -or $state.dirty -or
               $state.samples.Count -ne 4 -or ($state.samples.tick -join ',') -cne '0,17,17,17' -or
               ($state.samples.rgb -join ',') -cne '0C2034,60F1C8,B5FFE9,60F1C8'){
                throw 'Missing visual evidence for launch button'
            }
            continue
        }
        if($Bindings){
            $state=$detail.state
            if($detail.case -cne 'bindings' -or $state.confirm -or !$state.dirty -or $state.layers -ne 19 -or
                $state.selected -ne 17 -or $state.uid -ne 19 -or $state.parentUid -ne 0 -or
                $state.tick -ne 1 -or $state.particles -ne 32 -or $state.render.batches -ne 3 -or
                $state.checks -ne [regex]::Matches($instructions,'(?m)^expect\t').Count){
                throw 'Missing stable UID, particle or batch evidence'
            }
        }
        if($index -eq 3 -and ($detail.case -cne 'order' -or $detail.state.confirm -or
            $detail.state.selected -ne 10 -or $detail.state.parent -ne 9 -or $detail.state.sibling -ne 0 -or
            $detail.state.undo -ne 4 -or $detail.state.layers -ne 19 -or !$detail.state.dirty)){
            throw 'Unverified sibling and parent after reordering and redo'
        }
    }
    'PASS canvas plan and visual evidence'
}finally{Close-BeRunCache $lease}
