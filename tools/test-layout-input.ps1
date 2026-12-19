#requires -Version 7.5
# Recheck saved layout results. Use -Negative to replay a failing assertion.
param([string]$Summary,[string]$LayoutFile,[switch]$Negative,[switch]$InvalidLayout,[switch]$PlanOnly)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=Split-Path $PSScriptRoot
. "$root/scripts/guard.ps1"
. "$root/editor/tools/layout-plan.ps1"
$original=Read-BeLayoutPlan "$root/examples/input/docking.steps.tsv"
$edges=Read-BeLayoutPlan "$root/examples/input/docking-edges.steps.tsv"
$groups=Read-BeLayoutPlan "$root/examples/input/docking-groups.steps.tsv"
$snap=Read-BeLayoutPlan "$root/examples/input/docking-snap.steps.tsv"
$lease=New-BeRunCache
try {
    $file="$($lease.FullName)/plan.tsv"
    foreach ($bad in @("import-layout","expect`timported`ttrue","dock`tGame`tScene`tAway","dock`tSave`tGame`tRight","resize`tResizeLeft`t0",
        "snap-resize`tResizeDock`t0","snap-resize`tResizeX`t10","cancel-snap-resize`tResizeLeft`t1000",
        "capture`tsnap`tResizeLeft`t0","expect`tshare`tResizeMiddle`t101","expect`tshare`tResizeMiddle`t-1",
        "resize`tResizeDock`t1000","reset`tResizeLeft`t1","click`tFile","expect`tundo`t33","capture`tfile",
        "dock`tScene`tWorkspace`tCenter","cancel-dock`tProject`tWorkspace`tCenter","dock`tWorkspace`tGame`tTop",
        "dock`tInspector`tWorkspace`tLeft","expect`tedge`tScene`tCenter`ttrue","expect`tedge`tGame`tRight`tTrue",
        "expect`tedge`tHierarchyTab`tBottom`tfalse","expect`tedge`tDock`tTop`ttrue","expect`tleftOf`tWorkspace`tGame`tfalse",
        "dock-group`tScene`tWorkspace`tLeft","cancel-dock-group`tproject`tWorkspace`tRight",
        "dock-group`tConsole`tWorkspace`tCenter","merge-group`tProject`tScene`tAfter","merge-group`tPanels`tAgent`tafter",
        "cancel-merge-group`tDock`tProject`tBefore","expect`ttogether`tAgent`tHierarchy`ttrue","expect`ttogether`tConsole`tPanels`tFalse",
        "expect`tcustom`tTrue",("capture`n"*6),("undo`n"*64))){
        [IO.File]::WriteAllText($file,"$bad`ncapture`nexpect`tcustom`tfalse")
        $thrown=$false
        try { $null=Read-BeLayoutPlan $file } catch { $thrown=$true }
        if (!$thrown) {throw "Unexpectedly accepted $bad"}
    }
    $sampleFile="$($lease.FullName)/sample.bel"
    foreach ($length in 0,1025) {
        [IO.File]::WriteAllBytes($sampleFile,[byte[]]::new($length))
        $rejected=$false
        try { $null=Read-BeLayoutFile $sampleFile } catch { $rejected=$true }
        if (!$rejected) { throw "Unexpectedly accepted $length bytes" }
    }
    $rect=@{x=0;y=56;w=1920;h=996}
    $sample=@{edgePane='Dock1';panels=@{Dock1=$rect}}
    foreach ($side in 'Top','Bottom','Left','Right') {
        $rows=foreach ($name in 'Game','Scene','Hierarchy','Inspector','Project','Console','Agent','Performance','Panels') {
            $tab=if ($name -in 'Hierarchy','Inspector') {"${name}Tab"}else{$name}
            "dock`t$tab`tWorkspace`t$side"
            "cancel-dock`t$tab`tWorkspace`t$side"
            "expect`tedge`t$name`t$side`ttrue"
        }
        [IO.File]::WriteAllLines($file,[string[]]($rows+'capture'))
        $parsed=Read-BeLayoutPlan $file
        if ($parsed.checks -ne 9 -or $parsed.lines.Count -ne 28) {throw "Missing edge instructions for $side"}
        $rect.x=0;$rect.y=56;$rect.w=1920;$rect.h=996
        $span='w'
        if ($side -in 'Top','Bottom') {
            $rect.h=300
            if ($side -eq 'Bottom') {$rect.y+=696}
        } else {
            $rect.w=490;$span='h'
            if ($side -eq 'Right') {$rect.x+=1430}
        }
        if (!(Test-BeWorkspaceEdge $sample Console $side 1920 1080)) {throw "Full $side edge rejected"}
        $rect[$span]-=1
        if (Test-BeWorkspaceEdge $sample Console $side 1920 1080) {throw "Partial $side edge accepted"}
    }
    $pair=@{firstGroup='Dock';secondGroup='Dock4';panels=@{Dock=$rect;Dock4=$rect}}
    if (Test-BeToolPair $pair) {throw 'Different tool groups matched'}
    $pair.secondGroup='Dock'
    if (!(Test-BeToolPair $pair)) {throw 'Shared tool group rejected'}
    $pair.toolTabs=@{Dock=@('Project','Performance','Agent','Panels');Dock4=@('Console')}
    $pair.toolGroups=@{Dock='Project';Dock4='Console'}
    $pair.instruction="expect`ttogether`tProject`tPanels`ttrue"
    Assert-BeToolTabs $pair
    foreach ($bad in 'duplicate','inactive','ownership') {
        $pair.toolTabs.Dock4=@('Console')
        $pair.toolGroups.Dock4='Console'
        if ($bad -eq 'duplicate') {$pair.toolTabs.Dock4=@('Console','Panels')}
        if ($bad -eq 'inactive') {$pair.toolGroups.Dock4='Agent'}
        if ($bad -eq 'ownership') {$pair.secondGroup='Dock4'}
        $rejected=$false
        try {Assert-BeToolTabs $pair} catch {$rejected=$true}
        if (!$rejected) {throw "Accepted corrupt tool report $bad"}
    }
    if ($PlanOnly) {
        if ($Negative -or $Summary) {throw 'Run -PlanOnly separately'}
        "PASS layout parser and edge geometry. Edge example $($edges.lines.Count) steps, $($edges.checks) assertions, $($edges.captures) captures"
        "Group example $($groups.lines.Count) steps, $($groups.checks) assertions, $($groups.captures) captures"
        return
    }
    if ($InvalidLayout) {
        # The prefix alone is a valid classic layout. Preserve its trailing NUL
        # and junk up to the native import boundary and require a failure frame.
        $plan=Read-BeLayoutPlan "$root/examples/input/import-layout.steps.tsv" -ImportLayout
        [IO.File]::WriteAllBytes($sampleFile,[Text.Encoding]::ASCII.GetBytes("BEL1`n100:100:0:0:0`n0`n0`n0`0extra"))
        $out=& ([Environment]::ProcessPath) -NoProfile -File "$root/tools/be.ps1" cui layout $sampleFile
        if ($LASTEXITCODE -ne 1) {throw "Expected an invalid file, got $LASTEXITCODE $out"}
        $proof=$out | ConvertFrom-Json
        if ($proof.ok -or $proof.runs.Count -ne 2) {throw 'Missing invalid file results'}
        "Rejected layout report $($proof.html)"
    } elseif ($Negative) {
        [IO.File]::WriteAllText($file,"resize`tResizeMiddle`t24`nexpect`tauto`tmiddle`ttrue`ncapture")
        $plan=Read-BeLayoutPlan $file
        $out=& ([Environment]::ProcessPath) -NoProfile -File "$root/tools/be.ps1" cui docking $file
        if ($LASTEXITCODE -ne 1) {throw "Expected a layout assertion failure, got $LASTEXITCODE $out"}
        $proof=$out | ConvertFrom-Json
        if ($proof.ok -or $proof.runs.Count -ne 2) { throw 'Missing negative results' }
        "Failed layout report $($proof.html)"
    } elseif ($Summary) {
        $proof=Get-Content -LiteralPath $Summary -Raw | ConvertFrom-Json
        $plan=if ($proof.planSha256 -ceq $snap.sha) {$snap} elseif ($proof.planSha256 -ceq $groups.sha) {$groups} elseif ($proof.planSha256 -ceq $edges.sha) {$edges} else {$original}
        if ($LayoutFile) {
            $plan=Read-BeLayoutPlan "$root/examples/input/import-layout.steps.tsv" -ImportLayout
            $sourceHash=[Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData((Read-BeLayoutFile $LayoutFile)))
        }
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
        if ($InvalidLayout) {
            if ($run.ok -or $run.reason -cne 'invalid_layout' -or $run.failedStep -ne 2 -or $run.steps -ne 2 -or
                $report.frames.Count -ne 2 -or $report.trace[-1].undo -ne 0 -or
                $report.trace[0].layoutSha256 -cne $report.trace[-1].layoutSha256) {
                throw "Invalid layout changed the workspace in $id"
            }
        } elseif ($Negative) {
            if ($run.ok -or $run.failedStep -ne 2 -or $run.reason -cne 'expectation_failed' -or $run.observed -cne 'false' -or
                $run.steps -ne 2 -or $report.frames.Count -ne 1 -or $report.trace[-1].frame -cne 'step-2') {
                throw "Missing failed assertion in $id"
            }
        } else {
            if (!$run.ok -or $run.failedStep -or $run.steps -ne $plan.lines.Count -or $run.checks -ne $plan.checks -or $report.frames.Count -ne $plan.captures) {
                throw "Missing layout steps in $id"
            }
            if ($plan.sha -ceq $snap.sha) {
                $trace=$report.trace
                foreach ($pair in @(@(1,10,60),@(19,23,55))) {
                    $preview=$trace[$pair[0]]
                    $committed=$trace[$pair[1]]
                    $p=$preview.panels
                    $a,$b=if ($pair[0] -eq 1) { $p.Hierarchy.w,$p.Dock.w } else { $p.Scene.h,$p.Game.h }
                    if ($a -le 0 -or $b -le 0 -or [math]::Abs($a-($a+$b)*$pair[2]/100.0) -gt 0.5 -or
                        $preview.previewShare -ne $pair[2] -or $committed.undo -ne $preview.undo+1 -or
                        $preview.layoutSha256 -ceq $committed.layoutSha256) {
                        throw "Wrong snapped ratio or preview history in $id"
                    }
                    foreach ($pane in $p.Keys) {
                        foreach ($axis in 'x','y','w','h') {
                            if ($p[$pane][$axis] -ne $committed.panels[$pane][$axis]) {
                                throw "Snapped preview and release differ for $pane.$axis in $id"
                            }
                        }
                    }
                }
            } elseif ($plan.sha -cin $edges.sha,$groups.sha) {
                $trace=$report.trace
                if ($plan.sha -ceq $groups.sha) {
                    # Pulling out an inactive Console must leave Project visible.
                    foreach($n in 0,5,8,14,23){
                        if ($trace[$n].toolGroups.Dock -cne 'Project' -or
                            ($trace[$n].toolTabs.Dock -join ',') -cne 'Project,Performance,Agent,Panels') {
                            throw "Original strip or active tool changed in $id"
                        }
                    }
                    foreach($n in 17,28){
                        if ($trace[$n].toolGroups.Dock -cne 'Project' -or
                            ($trace[$n].toolTabs.Dock -join ',') -cne 'Project,Performance,Agent,Panels,Console') {
                            throw "Merged strip lost its order or active tool in $id"
                        }
                    }
                }
                # Cancellation must leave every panel unchanged, and undo/redo must restore all rectangles.
                $pairs=@(@(0,3),@(7,17),@(11,22))
                if ($plan.sha -ceq $groups.sha) {$pairs=@(@(0,5),@(8,14),@(8,23),@(17,28))}
                foreach ($pair in $pairs) {
                    $left=$trace[$pair[0]].panels
                    $right=$trace[$pair[1]].panels
                    if ($left.Count -ne $right.Count) {throw "Panel count changed in $id"}
                    foreach ($name in $left.Keys) {
                        foreach ($axis in 'x','y','w','h') {
                            if ($left[$name][$axis] -ne $right[$name][$axis]) {throw "Panel mismatch $name.$axis in $id"}
                        }
                    }
                }
            } elseif ($LayoutFile) {
                if ($report.trace[-1].layoutSha256 -cne $sourceHash -or $run.layoutSha256 -cne $sourceHash -or
                    (Get-FileHash -LiteralPath $run.layoutFile).Hash.ToLowerInvariant() -cne $sourceHash) {
                    throw "Imported layout digest mismatch in $id"
                }
            } else {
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
        }
        for ($i=0;$i -lt $report.trace.Count;$i++){
            $row=$report.trace[$i]
            if ($row.instruction -cne $plan.lines[$i]) { throw "Instruction mismatch $id step $($i+1)" }
            if ($row.Contains('toolTabs')) { Assert-BeToolTabs $row }
            $parts=$row.instruction.Split([char]9)
            if (!$Negative -and $parts[0] -ceq 'expect') {
                if ($row.observed -cne $parts[-1]) {throw "Assertion mismatch $id step $($i+1)"}
                if ($parts[1] -ceq 'together') {
                    $actual=Test-BeToolPair $row
                    if ($actual.ToString().ToLowerInvariant() -cne $row.observed) {throw "Tool group mismatch $id step $($i+1)"}
                }
                if ($parts[1] -ceq 'edge') {
                    $actual=Test-BeWorkspaceEdge $row $parts[2] $parts[3] $run.width $run.height
                    if ($actual.ToString().ToLowerInvariant() -cne $row.observed) {throw "Edge mismatch $id step $($i+1)"}
                }
            }
            if (!$row.Contains('frame')) {continue}
            $frame="step-$($i+1)"
            $bel=Join-Path (Split-Path $run.report) "$frame.bel"
            if ($row.layoutFile -cne "$frame.bel" -or $row.Contains('portable') -or
                (Get-FileHash -LiteralPath $bel).Hash.ToLowerInvariant() -cne $row.layoutSha256) {
                throw "Mismatched layout $id $frame"
            }
            $png=Join-Path (Split-Path $run.report) "$frame.png"
            if ($row.frame -cne $frame -or (Get-FileHash -LiteralPath $png).Hash.ToLowerInvariant() -cne $report.frames[$frame]) {
                throw "Mismatched PNG $id $frame"
            }
        }
    }
    "PASS $($seen.Count) recording runs, plan bounds, panel geometry and image digests. Expected failure = $($Negative -or $InvalidLayout)"
} finally {Close-BeRunCache $lease}
