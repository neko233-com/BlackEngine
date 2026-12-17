#requires -Version 7.7
param([ValidateSet('open','all','json')][string]$View='open')
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
$entries=@(foreach($area in 'engine','editor'){
    $folder=if($area -eq 'editor'){'editor/openspec/changes'}else{'openspec/changes'}
    foreach($item in Get-ChildItem -Directory -LiteralPath "$root/$folder" | Sort-Object Name){
        if($item.Name -eq 'archive' -or $item.LinkType){continue}
        $path="$folder/$($item.Name)/tasks.md"
        $done=0;$pending=0;$next='';$fenced=$false
        $exists=Test-Path -LiteralPath "$root/$path" -PathType Leaf
        if($exists){
            foreach($line in [IO.File]::ReadLines("$root/$path")){
                if($line -match '^\s*(?:`{3,}|~{3,})'){$fenced=!$fenced;continue}
                if(!$fenced -and $line -match '^\s*[-*+]\s+\[([ xX])\]\s+(.+)$'){
                    if($Matches[1] -eq ' '){
                        $pending++
                        if(!$next){$next=$Matches[2]}
                    }else{$done++}
                }
            }
        }
        $state=if(!$exists){'missing'}elseif($pending){'open'}elseif($done){'checked'}else{'untracked'}
        [pscustomobject]@{area=$area;name=$item.Name;state=$state;checked=$done;pending=$pending;next=$next;path=$path}
    }
})
$summary=[ordered]@{
    schema='blackengine.goals/1'
    changes=$entries.Count
    open=@($entries | Where-Object state -eq 'open').Count
    unchecked=@($entries | Where-Object state -in 'missing','untracked').Count
    pending=($entries | Measure-Object -Property pending -Sum).Sum
}
if($View -eq 'json'){
    $summary.entries=$entries
    $summary | ConvertTo-Json -Depth 5 -Compress
    return
}
"OpenSpec   $($summary.changes) changes   $($summary.pending) pending tasks   $($summary.unchecked) without checklists"
'Checkboxes reflect planning status only. Check test evidence separately.'
foreach($row in $entries){
    if($View -eq 'open' -and $row.state -eq 'checked'){continue}
    "[$($row.area)] $($row.name)   $($row.state)   $($row.pending) pending"
    if($row.next){"  $($row.next)"}
    "  $($row.path)"
}
