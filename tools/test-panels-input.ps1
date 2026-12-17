#requires -Version 7.7
# Recheck the packaged breakpoint example against its original data, actual
# pointer rectangles and PNG bytes. No application or browser is launched.
param([Parameter(Mandatory)][string]$Summary)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=Split-Path $PSScriptRoot
. "$root/scripts/guard.ps1"
. "$root/editor/tools/layout-plan.ps1"
$example="$root/editor/examples/Panels/Editor"
$plan=Read-BeLayoutPlan "$root/examples/input/panels-breakpoints.steps.tsv" -Panels
$manifest=(Get-FileHash -LiteralPath "$example/panels.beui").Hash.ToLowerInvariant()
$theme=(Get-FileHash -LiteralPath "$example/theme.css").Hash.ToLowerInvariant()
$lease=New-BeRunCache
try {
    $dir=$lease.FullName
    $path="$dir/case.tsv"
    foreach($bad in "capture`tdesigner`t159`t400","capture`tdesigner`t601`t400","capture`tdesigner`t280`t127",
        "capture`tdesigner`t280`t631","page`t../external","page`tName","click`tSave","expect`tgrid`twidth`t320",
        "capture`tpanels`nexpect`tgrid`tunknown`t2","import-layout","dock`tGame`tScene`tCenter"){
        [IO.File]::WriteAllText($path,"$bad`ncapture`tpanels`nexpect`tmanifest`ttrue")
        $rejected=$false
        try {$null=Read-BeLayoutPlan $path -Panels} catch {$rejected=$true}
        if(!$rejected){throw "Accepted invalid instruction $bad"}
    }
    [IO.File]::WriteAllText("$dir/toolbar.beui",'not part of panel tests')
    [IO.File]::WriteAllText("$dir/main.wang",'must not be staged')
    foreach($n in -1,65537,65536){
        if($n -ge 0){[IO.File]::WriteAllBytes("$dir/panels.beui",[byte[]]::new($n))}
        $rejected=$false
        try {$files=Read-BeProjectStyles $dir -Panels} catch {$rejected=$true}
        if($rejected -ne ($n -ne 65536)){throw "Manifest size check failed $n"}
    }
    if($files.Count -ne 1 -or $files['panels.beui'].Length -ne 65536){throw 'Unexpected project input'}
} finally {Close-BeRunCache $lease}
$proof=Get-Content -LiteralPath $Summary -Raw|ConvertFrom-Json -AsHashtable
if(!$proof.ok -or $proof.manifestSha256 -cne $manifest -or $proof.planSha256 -cne $plan.sha -or $proof.runs.Count -notin 2,6){
    throw 'Expected successful breakpoint sample'
}
$seen=@{}
foreach($run in $proof.runs){
    $id="$($run.width)x$($run.height)-$($run.template)"
    if($seen[$id] -or $id -cnotmatch '^(1920x1080|2560x1440|3840x2088)-demo[23]d$'){throw "Unexpected run $id"}
    $seen[$id]=$true
    $dir=Split-Path $run.report
    $data=Get-Content -LiteralPath $run.report -Raw|ConvertFrom-Json -AsHashtable
    if(!$data.ok -or !$run.ok -or $data.manifestSha256 -cne $manifest -or $data.planSha256 -cne $plan.sha -or
        $data.styles.unity.applied -cne $theme -or $data.trace.Count -ne $plan.lines.Count -or
        $data.checks -ne $plan.checks -or $data.frames.Count -ne $plan.captures -or $data.manifestError){
        throw "Incomplete evidence for $id"
    }
    $page=''
    for($i=0;$i -lt $data.trace.Count;$i++){
        $row=$data.trace[$i]
        if($row.instruction -cne $plan.lines[$i]){throw "Changed plan in $id"}
        $parts=$row.instruction.Split([char]9)
        if($parts[0] -ceq 'page'){$page=$parts[1]}
        if($parts[0] -ceq 'expect' -and $row.observed -cne $parts[-1]){throw "Bad assertion $id step $($i+1)"}
        if($parts[0] -cne 'capture'){continue}
        $g=$row.designerGrid
        $frame="step-$($i+1)"
        if($row.frame -cne $frame -or $g.page -cne $page -or $g.width -ne [int]$parts[2] -or $g.height -ne [int]$parts[3] -or
            (Get-FileHash -LiteralPath "$dir/$frame.png").Hash -ne $data.frames[$frame]){throw "Wrong frame $id $frame"}
        $cells=@{}
        foreach($line in [IO.File]::ReadLines("$dir/$frame.hits.tsv")){
            if($line -cmatch '^pd:preview:(\d+)\t(\d+)\t(\d+)\t(\d+)\t(\d+)$'){
                $cells[[int]$Matches[1]]=@{x=[int]$Matches[2];y=[int]$Matches[3];w=[int]$Matches[4];h=[int]$Matches[5]}
            }
        }
        $cols=[int]$g.metricColumns
        if($cols -lt 1 -or !$cells[1] -or !$cells[$cols]){throw "Missing first row $id $frame"}
        for($k=1;$k -le $cols;$k++){
            $cell=$cells[$k]
            if($cell.y -ne $cells[1].y -or $cell.h -ne 60 -or $cell.w -lt 142){throw "Metric bounds $id $frame"}
            if($k -gt 1 -and $cell.x-$cells[$k-1].x-$cells[$k-1].w -ne $g.columnGap){throw "Horizontal gap $id $frame"}
        }
        if($cells[$cols].x+$cells[$cols].w-$cells[1].x -ne $g.width-2*$g.padding-5 -or
            $cells[$cols+1].y-$cells[1].y-60 -ne $g.rowGap){throw "Measured grid mismatch $id $frame"}
    }
}
"PASS $($seen.Count) panel runs, dimensions, pointer geometry, plan bounds and digests"
