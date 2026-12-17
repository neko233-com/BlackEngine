#requires -Version 7.7
# Recheck saved layout results. Use -Negative to replay a failing assertion.
param([string]$Summary,[switch]$Negative)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=Split-Path $PSScriptRoot
. "$root/scripts/guard.ps1"
. "$root/editor/tools/layout-plan.ps1"
$original=Read-BeLayoutPlan "$root/examples/input/docking.steps.tsv"
$lease=New-BeRunCache
try {
    $file="$($lease.FullName)/plan.tsv"
    foreach ($bad in @("dock`tGame`tScene`tAway","dock`tSave`tGame`tRight","resize`tResizeLeft`t0",
        "resize`tResizeDock`t1000","reset`tResizeLeft`t1","click`tFile","expect`tundo`t33","capture`tfile",
        "expect`tcustom`tTrue",("capture`n"*6),("undo`n"*64))){
        [IO.File]::WriteAllText($file,"$bad`ncapture`nexpect`tcustom`tfalse")
        $thrown=$false
        try { $null=Read-BeLayoutPlan $file } catch { $thrown=$true }
        if (!$thrown) {throw "Unexpectedly accepted $bad"}
    }
    if ($Negative) {
        [IO.File]::WriteAllText($file,"resize`tResizeMiddle`t24`nexpect`tauto`tmiddle`ttrue`ncapture")
        $plan=Read-BeLayoutPlan $file
        $out=& "$PSHOME/pwsh.exe" -NoProfile -File "$root/tools/be.ps1" cui docking $file
        if ($LASTEXITCODE -ne 1) {throw "Expected a layout assertion failure, got $LASTEXITCODE $out"}
        $proof=$out | ConvertFrom-Json
        if ($proof.ok -or $proof.runs.Count -ne 2) { throw 'Missing negative results' }
        "Failed layout report $($proof.html)"
    } elseif ($Summary) {
        $proof=Get-Content -LiteralPath $Summary -Raw | ConvertFrom-Json
        $plan=$original
        if (!$proof.ok -or $proof.runs.Count -notin 2,6) {throw 'Expected successful sample runs'}
    } else { throw 'Specify -Summary for a successful docking sample or -Negative for an isolated failing plan' }
    if ($proof.planSha256 -cne $plan.sha -or $proof.backend -cne 'recording') {throw 'Different plan or backend'}
    $seen=@{}
    foreach ($run in $proof.runs) {
        $id="$($run.width)x$($run.height)-$($run.template)"
        if ($seen.ContainsKey($id) -or $id -cnotmatch '^(1920x1080|2560x1440|3840x2088)-demo[23]d$') {throw "Unexpected run $id"}
        $seen[$id]=$true
        $report=Get-Content -LiteralPath $run.report -Raw | ConvertFrom-Json -AsHashtable
        if ($report.schema -cne 'blackengine.layout-replay/1' -or $report.planSha256 -cne $plan.sha -or
            $report.backend -cne 'recording' -or $run.ok -ne $report.ok -or $run.steps -ne $report.trace.Count -or
            $run.checks -ne $report.checks -or $run.template -cne $report.template -or $run.width -ne $report.width -or $run.height -ne $report.height) {
            throw "Inconsistent run $id"
        }
        if ($Negative) {
            if ($run.ok -or $run.failedStep -ne 2 -or $run.reason -cne 'expectation_failed' -or $run.observed -cne 'false' -or
                $run.steps -ne 2 -or $report.frames.Count -ne 1 -or $report.trace[-1].frame -cne 'step-2') {
                throw "Missing failed assertion in $id"
            }
        } else {
            if (!$run.ok -or $run.failedStep -or $run.steps -ne $plan.lines.Count -or $run.checks -ne $plan.checks -or $report.frames.Count -ne $plan.captures) {
                throw "Missing layout steps in $id"
            }
            $trace=$report.trace
            $before=$trace[0].panels
            $after=$trace[5].panels
            $nested=$trace[16].panels
            $side=$trace[20].panels
            if ($before.Scene.w -ne $after.Scene.w -or $before.Inspector.w -ne $after.Inspector.w -or
                [Math]::Abs($after.Hierarchy.w-$before.Hierarchy.w-24) -gt 1 -or
                $nested.Hierarchy.y+$nested.Hierarchy.h -gt $nested.Dock.y -or
                $side.Scene.x+$side.Scene.w -gt $side.Game.x -or $side.Scene.y -ne $side.Game.y -or
                $trace[25].panels.Game.y -ne $nested.Game.y -or $trace[27].panels.Game.x -ne $side.Game.x) {
                throw "Unexpected panel coordinates in $id"
            }
        }
        for ($i=0;$i -lt $report.trace.Count;$i++){
            $row=$report.trace[$i]
            if ($row.instruction -cne $plan.lines[$i]) { throw "Instruction mismatch $id step $($i+1)" }
            if (!$row.Contains('frame')) {continue}
            $frame="step-$($i+1)"
            $png=Join-Path (Split-Path $run.report) "$frame.png"
            if ($row.frame -cne $frame -or (Get-FileHash -LiteralPath $png).Hash.ToLowerInvariant() -cne $report.frames[$frame]) {
                throw "Mismatched PNG $id $frame"
            }
        }
    }
    "PASS $($seen.Count) recording runs, plan bounds, panel geometry and image digests. Expected failure = $Negative"
} finally {Close-BeRunCache $lease}
