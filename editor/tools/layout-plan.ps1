#requires -Version 7.7
# Bounded, data-only layout scenarios. No application paths or arbitrary
# control names are accepted from a plan.
function Read-BeProjectStyles([string]$Folder) {
    $dir=Get-Item -LiteralPath $Folder -Force -ErrorAction Stop
    if ($dir -isnot [IO.DirectoryInfo]) {throw 'Expected a directory containing theme.css or admin.css'}
    for ($parent=$dir; $parent; $parent=$parent.Parent) {
        if ($parent.Attributes.HasFlag([IO.FileAttributes]::ReparsePoint)) {throw 'Linked theme directory'}
    }
    $files=@{}
    foreach ($name in 'theme.css','admin.css') {
        $items=@($dir.GetFileSystemInfos($name))
        if (!$items.Count) {continue}
        $file=$items[0]
        if ($items.Count -ne 1 -or $file -isnot [IO.FileInfo] -or $file.LinkType -or
            $file.Attributes.HasFlag([IO.FileAttributes]::ReparsePoint)) {throw "Expected a regular $name"}
        $stream=$file.OpenRead()
        try {
            if ($stream.Length -gt 49152) {throw "Maximum size of $name is 48 KiB"}
            $bytes=[byte[]]::new($stream.Length)
            $stream.ReadExactly($bytes)
            $files[$name]=$bytes
        } finally { $stream.Dispose() }
    }
    if (!$files.Count) {throw 'Expected theme.css or admin.css'}
    return $files
}

function Read-BeLayoutPlan([string]$File) {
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
    $split='Resize(?:Left|Right|Middle|Dock|Extra[1-4])'
    $captures=0
    $checks=0
    $i=0
    foreach ($line in $lines) {
        $i++
        if ($line -cmatch "\Acapture(?:\t(?:overview|diagnostics|panels))?\z") { $captures++; continue }
        if ($line -cin 'undo','redo' -or $line -cmatch "\Areset\t$split\z") { continue }
        if ($line -cmatch "\A(?:cancel-)?resize\t$split\t-?[1-9][0-9]{0,2}\z") { continue }
        if ($line -cmatch "\A(?:cancel-)?dock\t(?:Scene|Game|HierarchyTab|InspectorTab|Project|Console|Performance|Agent|Panels)\t$pane\t(?:Left|Right|Top|Bottom|Center)\z") { continue }
        if ($line -cmatch "\Aexpect\t(?:(?:styles|custom|auto\t(?:left|right|middle|dock)|(?:above|leftOf)\t$pane\t$pane)\t(?:true|false)|(?:undo|redo)\t(?:0|[1-9]|[12][0-9]|3[0-2]))\z") {
            $checks++; continue
        }
        throw "Invalid layout instruction at line $i"
    }
    if ($checks -lt 1 -or $captures -lt 1 -or $captures -gt 6) { throw 'Include an expectation and 1..6 captures' }
    return @{lines=$lines;body=$body;checks=$checks;captures=$captures;sha=[Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($bytes))}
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
            if ($draw.Count -lt 60 -or $draw[0] -cne "size`t$W`t$H" -or $hits.Count -lt 15) {throw "Incomplete frame $frame"}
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
    for ($i=0;$i -lt $steps;$i++) {
        $row=$result.trace[$i]
        $line=$Plan.lines[$i]
        $step=$i+1
        $row.instruction=$line
        if (!$row.panels.Scene -or !$row.panels.Game) { throw "No panel data at step $step" }
        if ($line.Split([char]9)[0] -ceq 'capture' -or $step -eq $result.failedStep) {
            if ($row.frame -cne "step-$step" -or !$frames.Contains($row.frame)) { throw "Missing layout frame at step $step" }
        } elseif ($row.Contains('frame')) { throw 'Unexpected frame' }
        if ($line.StartsWith("expect`t")) {
            $expectedChecks++
            $expected=$line.Split([char]9)[-1]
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
    $result.width=$W
    $result.height=$H
    $result.events=$events
    $result.frames=$frames
    [IO.File]::WriteAllText("$dir/report.json",($result|ConvertTo-Json -Depth 10 -Compress))
    return [ordered]@{ok=$ok;styles=$result.styles;template=$Mode;width=$W;height=$H;steps=$steps;events=$events;checks=$result.checks;
        failedStep=$result.failedStep;reason=$result.reason;observed=$result.observed;report="$dir/report.json"}
}
