#requires -Version 7.5
param([ValidateSet('open','all','json','pending','report')][string]$View='open')
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
$items=[Collections.Generic.List[object]]::new()
$entries=@(foreach($area in 'engine','editor'){
    $folder=if($area -eq 'editor'){'editor/openspec/changes'}else{'openspec/changes'}
    foreach($item in Get-ChildItem -Directory -LiteralPath "$root/$folder" | Sort-Object Name){
        if($item.Name -eq 'archive' -or $item.LinkType){continue}
        $path="$folder/$($item.Name)/tasks.md"
        $done=0;$pending=0;$next='';$fenced=$false
        $exists=Test-Path -LiteralPath "$root/$path" -PathType Leaf
        if($exists){
            $number=0
            foreach($line in [IO.File]::ReadLines("$root/$path")){
                $number++
                if($line -match '^\s*(?:`{3,}|~{3,})'){$fenced=!$fenced;continue}
                if(!$fenced -and $line -match '^\s*[-*+]\s+\[([ xX])\]\s+(.+)$'){
                    if($Matches[1] -eq ' '){
                        $pending++
                        if($View -in 'pending','report'){
                            $items.Add([pscustomobject]@{area=$area;name=$item.Name;path=$path;line=$number;text=$Matches[2]})
                        }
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
if($View -eq 'pending'){
    $summary.schema='blackengine.pending/1'
    $summary.items=$items
    $summary.withoutChecklists=@($entries | Where-Object state -in 'missing','untracked')
    $summary | ConvertTo-Json -Depth 5 -Compress
    return
}
if($View -eq 'report'){
    '# 引擎与编辑器待办快照'
    ''
    "共 $($summary.changes) 个未归档专项，$($summary.open) 个有待办，$($summary.pending) 项未勾选，$($summary.unchecked) 个缺少有效清单。"
    ''
    '由 `pwsh -NoProfile -File ./tools/be.ps1 goals report` 生成。包含功能缺口和待验证事项，勾选状态不代表实机验收。另见[生产差距与测量口径](editor-production.md)。'
    ''
    '保留历史任务原文。旧条目里的 private GUI 指当前编辑器使用的独立公开 wang-gui Git 依赖，按工程锁定版本验证。'
    foreach($area in 'engine','editor'){
        $part=@($items | Where-Object area -eq $area)
        ''
        "## $area ($($part.Count))"
        foreach($group in $part | Group-Object name){
            ''
            "### $area / $($group.Name)"
            ''
            foreach($task in $group.Group){
                $label=[Net.WebUtility]::HtmlEncode($task.text).Replace('[','&#91;').Replace(']','&#93;').Replace('`','&#96;')
                "- [L$($task.line)](../$($task.path)#L$($task.line)) $label"
            }
        }
        foreach($row in $entries | Where-Object { $_.area -eq $area -and $_.state -in 'missing','untracked' }){
            "- $($row.name) 未找到有效清单，检查 $($row.path)"
        }
    }
    return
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
