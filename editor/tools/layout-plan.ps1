#requires -Version 7.7
# Bounded, data-only layout scenarios. No application paths or arbitrary
# control names are accepted from a plan.
function Read-BeProjectStyles([string]$Folder,[switch]$Panels) {
    $dir=Get-Item -LiteralPath $Folder -Force -ErrorAction Stop
    if ($dir -isnot [IO.DirectoryInfo]) {throw 'Expected a directory containing theme.css or admin.css'}
    for ($parent=$dir; $parent; $parent=$parent.Parent) {
        if ($parent.Attributes.HasFlag([IO.FileAttributes]::ReparsePoint)) {throw 'Linked theme directory'}
    }
    $files=@{}
    $names=@('theme.css','admin.css')
    if ($Panels) {$names+='panels.beui'}
    foreach ($name in $names) {
        $items=@($dir.GetFileSystemInfos($name))
        if (!$items.Count) {continue}
        $file=$items[0]
        if ($items.Count -ne 1 -or $file -isnot [IO.FileInfo] -or $file.LinkType -or
            $file.Attributes.HasFlag([IO.FileAttributes]::ReparsePoint)) {throw "Expected a regular $name"}
        $stream=$file.OpenRead()
        try {
            $limit=if ($name -eq 'panels.beui') {65536} else {49152}
            if ($stream.Length -gt $limit) {throw "Maximum size of $name is $limit bytes"}
            $bytes=[byte[]]::new($stream.Length)
            $stream.ReadExactly($bytes)
            $files[$name]=$bytes
        } finally { $stream.Dispose() }
    }
    if ($Panels -and !$files.ContainsKey('panels.beui')) {throw 'Expected panels.beui in Editor directory'}
    if (!$files.Count) {throw 'Expected theme.css or admin.css'}
    return $files
}

function Read-BeLayoutFile([string]$Path) {
    $file=Get-Item -LiteralPath $Path -Force -ErrorAction Stop
    if ($file -isnot [IO.FileInfo] -or $file.Extension -ine '.bel' -or $file.LinkType -or
        $file.Attributes.HasFlag([IO.FileAttributes]::ReparsePoint)) {throw 'Expected a regular .bel layout file'}
    for ($parent=$file.Directory; $parent; $parent=$parent.Parent) {
        if ($parent.Attributes.HasFlag([IO.FileAttributes]::ReparsePoint)) {throw 'Linked layout directory'}
    }
    $stream=$file.OpenRead()
    try {
        if ($stream.Length -lt 1 -or $stream.Length -gt 1024) {throw 'Expected 1..1024 .bel bytes'}
        $bytes=[byte[]]::new($stream.Length)
        $stream.ReadExactly($bytes)
        return ,$bytes
    } finally { $stream.Dispose() }
}

function Read-BeLayoutPlan([string]$File,[switch]$ImportLayout,[switch]$Panels) {
    $item=Get-Item -LiteralPath $File
    if ($item -isnot [IO.FileInfo] -or $item.LinkType -or $item.Extension -ine '.tsv') { throw 'Expected a regular layout TSV' }
    $stream=$item.OpenRead()
    try {
        if ($stream.Length -lt 1 -or $stream.Length -gt 8192) { throw 'Expected 1..8192 layout bytes' }
        $bytes=[byte[]]::new($stream.Length)
        $stream.ReadExactly($bytes)
    } finally { $stream.Dispose() }
    $body=[Text.UTF8Encoding]::new($false,$true).GetString($bytes).Replace("`r`n","`n")
    if ($body.EndsWith("`n")) { $body=$body.Substring(0,$body.Length-1) }
    $lines=$body.Split([char]10)
    if ($lines.Length -gt 64) { throw 'Expected at most 64 layout steps' }
    $pane='(?:Game|Scene|Hierarchy|Dock|Inspector)'
    $tools='(?:Project|Console|Performance|Agent|Panels)'
    $side='(?:Left|Right|Top|Bottom)'
    $split='Resize(?:Left|Right|Middle|Dock|Extra[1-4])'
    $captures=0
    $checks=0
    $i=0
    $hasGrid=$false
    $dashboard=$false
    foreach ($line in $lines) {
        $i++
        if ($Panels) {
            if ($line -cmatch "\Aexpect\tcell\t[a-z][a-z0-9_]{0,31}\t(?:row|column|span|width|height|x|y|depth)\t(?:0|[1-9][0-9]{0,4})\z") {
                if (!$hasGrid -or $dashboard) {throw "Cell assertion needs a preceding panel or designer capture at line $i"}
                $checks++;continue
            }
            if ($line -cmatch "\Aexpect\tgrid\t(?:columns|metricColumns|buttonColumns|spanning|fullRows|rows|maxDepth|visibleCount|groupCount|padding|columnGap|rowGap|content|width|height)\t(?:0|[1-9][0-9]{0,4})\z") {
                if (!$hasGrid) {throw "Grid assertion needs a preceding panel or designer capture at line $i"}
                $checks++;continue
            }
            $dashboard=$line -ceq "capture`toverview"
            if ($line -cmatch "\Aexpect\twindows\t[0-8]\z") {$checks++;continue}
            if ($line -cmatch "\Awindow\t(?:(?:open|close|dock)\t(?:Console|Performance|[a-z][a-z0-9_]{0,31})|(?:expand|collapse)\t[a-z][a-z0-9_]{0,31}|(?:toggle|jump)\t[a-z][a-z0-9_]{0,31}\t[a-z][a-z0-9_]{0,31})\z") {$hasGrid=$false;continue}
            if ($line -cmatch "\Acapture\twindow\t(?:Console|Performance|[a-z][a-z0-9_]{0,31})\z") {
                $hasGrid=$line -cmatch "\t[a-z][a-z0-9_]{0,31}\z";$captures++;continue
            }
            $hasGrid=$dashboard -or $line -cin "capture`tpanels","capture`tinspector"
            if($line -cmatch "\Atoggle-group\t(?:panels|inspector)\t[a-z][a-z0-9_]{0,31}\z"){continue}
            if ($line -cmatch "\Acapture\tdesigner\t([1-9][0-9]{2})\t([1-9][0-9]{2})(?:\t[a-z][a-z0-9_]{0,31})?\z") {
                if ([int]$Matches[1] -notin 160..600 -or [int]$Matches[2] -notin 128..630) {throw "Invalid preview size at line $i"}
                $hasGrid=$true;$captures++;continue
            }
            if ($line -cmatch "\Apage\t[a-z][a-z0-9_]{0,31}\z") {continue}
            if ($line -ceq "expect`tmanifest`ttrue") {$checks++;continue}
            if ($line -cnotin "expect`tstyles`ttrue","capture`tpanels","capture`toverview","capture`tdiagnostics","capture`tinspector") {
                throw "Invalid panel instruction at line $i"
            }
        }
        if ($line -cmatch "\Acapture(?:\t(?:overview|diagnostics|panels|inspector))?\z") { $captures++; continue }
        if ($ImportLayout -and $line -ceq 'import-layout') {continue}
        if ($ImportLayout -and $line -ceq "expect`timported`ttrue") {$checks++;continue}
        if ($line -cmatch "\A(?:float-console\t(?:open|move|cancel|resize|return|Dock[1-4]?)|component-order\t(?:material|transform|cancel))\z") {continue}
        if ($line -cmatch "\Aexpect\t(?:floating|materialFirst)\t(?:true|false)\z") {$checks++;continue}
        if ($line -cin 'undo','redo' -or $line -cmatch "\Areset\t$split\z") { continue }
        if ($line -cmatch "\A(?:cancel-)?(?:snap-)?resize\t$split\t-?[1-9][0-9]{0,2}\z") { continue }
        if ($line -cmatch "\Acapture\tsnap\t$split\t-?[1-9][0-9]{0,2}\z") { $captures++; continue }
        if ($line -cmatch "\Aexpect\tshare\t$split\t(?:0|[1-9][0-9]?|100)\z") { $checks++; continue }
        if ($line -cmatch "\A(?:cancel-)?dock\t(?:Scene|Game|HierarchyTab|InspectorTab|$tools)\t(?:$pane\t(?:$side|Center)|Workspace\t$side)\z") { continue }
        if ($line -cmatch "\A(?:cancel-)?dock-group\t$tools\t(?:$pane|Workspace)\t$side\z") { continue }
        if ($line -cmatch "\A(?:cancel-)?merge-group\t$tools\t$tools\t(?:Before|After)\z") { continue }
        if ($line -cmatch "\Aexpect\ttogether\t$tools\t$tools\t(?:true|false)\z") { $checks++; continue }
        if ($line -cmatch "\Aexpect\tedge\t(?:Scene|Game|Hierarchy|Inspector|$tools)\t$side\t(?:true|false)\z") { $checks++; continue }
        if ($line -cmatch "\Aexpect\t(?:(?:styles|custom|auto\t(?:left|right|middle|dock)|(?:above|leftOf)\t$pane\t$pane)\t(?:true|false)|(?:undo|redo)\t(?:0|[1-9]|[12][0-9]|3[0-2]))\z") {
            $checks++; continue
        }
        throw "Invalid layout instruction at line $i"
    }
    if ($checks -lt 1 -or $captures -lt 1 -or $captures -gt 6) { throw 'Include an expectation and 1..6 captures' }
    return @{lines=$lines;body=$body;checks=$checks;captures=$captures;sha=[Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($bytes))}
}

# Recompute spans from the recorded client pixels independently of the Wang assertion.
function Test-BeWorkspaceEdge($Row,[string]$Name,[string]$Side,[int]$W,[int]$H) {
    $pane=$Row.edgePane
    if ($Name -cin 'Scene','Game','Hierarchy','Inspector') {
        if ($pane -cne $Name) {throw "Wrong panel for $Name"}
    } elseif ($pane -cnotmatch '\ADock[1-4]?\z') {throw "Invalid tool group for $Name"}
    $r=$Row.panels[$pane]
    if (!$r -or $r.w -le 0 -or $r.h -le 0 -or $r.x -lt 0 -or $r.y -lt 56 -or
        $r.x+$r.w -gt $W -or $r.y+$r.h -gt $H-28) {throw "Invalid workspace rectangle for $pane"}
    $fullHeight=$r.y -eq 56 -and $r.h -eq $H-84
    $fullWidth=$r.x -eq 0 -and $r.w -eq $W
    switch -CaseSensitive ($Side) {
        'Left'   {return $fullHeight -and $r.x -eq 0}
        'Right'  {return $fullHeight -and $r.x+$r.w -eq $W}
        'Top'    {return $fullWidth -and $r.y -eq 56}
        'Bottom' {return $fullWidth -and $r.y+$r.h -eq $H-28}
        default  {throw "Unknown edge $Side"}
    }
}

function Test-BeToolPair($Row) {
    foreach ($group in $Row.firstGroup,$Row.secondGroup) {
        if ($group -cnotmatch '\ADock[1-4]?\z' -or !$Row.panels[$group] -or
            $Row.panels[$group].w -le 0 -or $Row.panels[$group].h -le 0) {throw 'Missing tool group rectangle'}
    }
    return $Row.firstGroup -ceq $Row.secondGroup
}

# Binding checks use the complete strip order, including tabs outside the
# visible scroll range. Geometry alone cannot prove which tools share a pane.
function Assert-BeToolTabs($Row) {
    $owners=@{}
    $strips=@($Row.panels.Keys | Where-Object {$_ -cmatch '\ADock[1-4]?\z'})
    if ($Row.toolTabs.Count -ne $strips.Count -or $Row.toolGroups.Count -ne $strips.Count) {
        throw 'Tool group count does not match the visible layout'
    }
    foreach ($group in $strips) {
        $tabs=$Row.toolTabs[$group]
        if ($tabs -isnot [array] -or !$tabs.Count -or $Row.toolGroups[$group] -cnotin $tabs) {
            throw "Missing active tab in $group"
        }
        foreach ($id in $tabs) {
            if ($id -cnotin 'Project','Console','Performance','Agent','Panels' -or $owners.ContainsKey($id)) {
                throw "Unexpected or duplicate tool $id"
            }
            $owners[$id]=$group
        }
    }
    if ($owners.Count -ne 5 -or $owners.Project -cne 'Dock') {throw 'Incomplete tool strips or missing Project anchor'}
    $argsList=$Row.instruction.Split([char]9)
    if ($argsList[0] -cne 'expect') {return}
    if ($argsList[1] -ceq 'together' -and
        ($owners[$argsList[2]] -cne $Row.firstGroup -or $owners[$argsList[3]] -cne $Row.secondGroup)) {
        throw 'Assertion disagrees with tool ownership'
    }
    if ($argsList[1] -ceq 'edge' -and $owners.ContainsKey($argsList[2]) -and $owners[$argsList[2]] -cne $Row.edgePane) {
        throw 'Edge assertion disagrees with tool ownership'
    }
}

function Export-BeLayoutRun($Plan,[string]$Log,[string]$OutDir,[string]$Mode,[int]$W,[int]$H) {
    $dir=(New-Item -Path $OutDir -ItemType Directory -ErrorAction Stop).FullName
    $state='idle'
    $result=$null
    $events=0
    $frames=[ordered]@{}
    $draw=[Collections.Generic.List[string]]::new()
    $hits=[Collections.Generic.List[string]]::new()
    foreach ($line in [IO.File]::ReadLines($Log)) {
        if ($result) { throw 'Unexpected trailing layout records' }
        if ($state -eq 'idle') {
            if ($line.StartsWith('@event ')) { $events++; continue }
            if ($line -cmatch '^@frame (step-[1-9][0-9]?)$') {
                $frame=$Matches[1]
                if ($frames.Contains($frame) -or $frames.Count -ge 7) {throw 'Unexpected layout frame'}
                $state='draw'
                $draw.Clear()
                $hits.Clear()
            } elseif ($line.StartsWith('@layout ')) {
                $result=$line.Substring(8) | ConvertFrom-Json -AsHashtable
            } else {throw "Unexpected layout output $line"}
        } elseif ($state -eq 'draw') {
            if ($line -ceq '@hits') { $state='hits' } else { $draw.Add($line) }
        } elseif ($line -ceq '@end') {
            $detached=$Plan.lines[[int]$frame.Substring(5)-1].StartsWith("capture`twindow`t")
            if ($draw[0] -cne "size`t$W`t$H" -or
                ($detached -and ($draw.Count -lt 8 -or !($hits -cmatch '^win:dock\t'))) -or
                (!$detached -and ($draw.Count -lt 60 -or $hits.Count -lt 15))) {throw "Incomplete frame $frame"}
            [IO.File]::WriteAllLines("$dir/$frame.tsv",$draw)
            [IO.File]::WriteAllLines("$dir/$frame.hits.tsv",$hits)
            $view=& "$PSScriptRoot/render-ui-frame.ps1" -Trace "$dir/$frame.tsv" -Output "$dir/$frame.png" -ContractFonts | ConvertFrom-Json
            if (!$view.ok -or $view.width -ne $W -or $view.height -ne $H) { throw "Invalid frame $frame" }
            $frames[$frame]=(Get-FileHash -LiteralPath "$dir/$frame.png").Hash.ToLowerInvariant()
            $state='idle'
        } else { $hits.Add($line) }
    }
    if (!$result -or $state -ne 'idle' -or !$frames.Count) { throw 'Missing layout proof' }
    $ok=$result.failedStep -eq 0
    $steps=$result.trace.Count
    if ($steps -lt 1 -or $steps -gt $Plan.lines.Count -or
        ($ok -and ($steps -ne $Plan.lines.Count -or $result.checks -ne $Plan.checks -or $frames.Count -ne $Plan.captures)) -or
        (!$ok -and ($result.failedStep -ne $steps -or !$result.reason))) {throw 'Incomplete layout trace'}
    $expectedChecks=0
    $lastGrid=$null
    for ($i=0;$i -lt $steps;$i++) {
        $row=$result.trace[$i]
        $line=$Plan.lines[$i]
        $step=$i+1
        $row.instruction=$line
        Assert-BeToolTabs $row
        if (!$row.panels.Scene -or !$row.panels.Game) { throw "No panel data at step $step" }
        if ($line.Split([char]9)[0] -ceq 'capture' -or $step -eq $result.failedStep) {
            if ($row.frame -cne "step-$step" -or !$frames.Contains($row.frame)) { throw "Missing layout frame at step $step" }
            if ($row.portable -cnotmatch '\ABEL[0-9]\n[A-Z0-9:\n]+\z' -or $row.portable.Length -gt 1024) {throw 'Unexpected BEL data'}
            $bytes=[Text.Encoding]::ASCII.GetBytes($row.portable)
            $hash=[Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($bytes))
            if ($hash -cne $row.layoutSha256) {throw 'Portable layout digest mismatch'}
            $row.layoutFile="$($row.frame).bel"
            $lastFile="$dir/$($row.layoutFile)"
            [IO.File]::WriteAllBytes($lastFile,$bytes)
            [void]$row.Remove('portable')
        } elseif ($row.Contains('frame')) { throw 'Unexpected frame' }
        if ($line.StartsWith("capture`tsnap`t") -and $step -ne $result.failedStep) {
            if (!$row.Contains('previewShare') -or $row.previewShare -notin 0..100) { throw "Missing divider preview at step $step" }
        }
        if ($line.StartsWith("capture`twindow`t") -and $step -ne $result.failedStep) {
            if ($row.window -cne $line.Split([char]9)[2] -or $row.editorWindows -cnotcontains $row.window) {throw 'Window capture mismatch'}
            if ($row.Contains('windowGrid')) {$lastGrid=$row.windowGrid}
        }
        if ($line -ceq "capture`tinspector" -and $row.Contains('inspectorGrid')) { $lastGrid=$row.inspectorGrid }
        if ($line -ceq "capture`toverview" -and $row.Contains('dashboardGrid')) { $lastGrid=$row.dashboardGrid }
        if ($line -ceq "capture`tpanels" -and $row.Contains('panelGrid')) {
            $lastGrid=$row.panelGrid
        }
        if ($line.StartsWith("capture`tdesigner`t") -and $step -ne $result.failedStep) {
            $dims=$line.Split([char]9)
            if (!$row.Contains('designerGrid') -or $row.designerGrid.width -ne [int]$dims[2] -or
                $row.designerGrid.height -ne [int]$dims[3]) {throw "Preview bounds mismatch at step $step"}
            $lastGrid=$row.designerGrid
        }
        if ($line.StartsWith("expect`t")) {
            $expectedChecks++
            $argsList=$line.Split([char]9)
            $expected=$argsList[-1]
            if ($argsList[1] -ceq 'windows' -and $row.observed -cne [string]$row.editorWindows.Count) {throw 'Window count mismatch'}
            if ($argsList[1] -cin 'grid','cell') {
                $metric=$lastGrid
                if ($argsList[1] -ceq 'cell') {
                    $metric=if($lastGrid -and $lastGrid.Contains('cells')){$lastGrid.cells[$argsList[2]]}
                }
                $field=$argsList[-2]
                $measured=if($metric -and $metric.Contains($field)){[string]$metric[$field]}else{'missing'}
                if($row.observed -cne $measured){throw "Grid assertion disagrees with frame at step $step"}
            }
            if ($argsList[1] -ceq 'together') {
                $actual=Test-BeToolPair $row
                if ($row.observed -cne $actual.ToString().ToLowerInvariant()) {throw "Group mismatch at step $step"}
            }
            if ($argsList[1] -ceq 'edge') {
                $actual=Test-BeWorkspaceEdge $row $argsList[2] $argsList[3] $W $H
                if ($row.observed -cne $actual.ToString().ToLowerInvariant()) {throw "Edge geometry mismatch at step $step"}
            }
            if (!$row.Contains('observed') -or ($step -ne $result.failedStep -and $row.observed -cne $expected)) { throw "Invalid layout assertion $step" }
        }
    }
    if ($result.checks -ne $expectedChecks) { throw 'Invalid layout check count' }
    if (!$result.styles.unity -or !$result.styles.admin) { throw 'Missing stylesheet diagnostics' }
    $result.schema='blackengine.layout-replay/1'
    $result.backend='recording'
    $result.ok=$ok
    $result.template=$Mode
    $result.planSha256=$Plan.sha
    if ($Plan.ContainsKey('manifestSha256')) {$result.manifestSha256=$Plan.manifestSha256}
    $result.width=$W
    $result.height=$H
    $result.events=$events
    $result.frames=$frames
    [IO.File]::WriteAllText("$dir/report.json",($result|ConvertTo-Json -Depth 10 -Compress))
    return [ordered]@{ok=$ok;styles=$result.styles;template=$Mode;width=$W;height=$H;steps=$steps;events=$events;checks=$result.checks;
        layoutFile=$lastFile;layoutSha256=$hash;manifestError=$result.manifestError;failedStep=$result.failedStep;reason=$result.reason;observed=$result.observed;report="$dir/report.json"}
}
