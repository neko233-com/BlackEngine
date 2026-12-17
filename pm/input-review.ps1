#requires -Version 7.7
# Render verified in-memory cases only. The PM verdict owns the final result.
function ConvertTo-InputHtml([object]$Value) {
    return [Net.WebUtility]::HtmlEncode([string]$Value)
}

function Get-InputReviewLink([string]$Directory,[string]$Target) {
    $from=[Uri]::new([IO.Path]::Combine($Directory,'index.html'))
    $uri=[Uri]::new($Target)
    if(!$uri.IsFile -or $uri.IsUnc){throw 'Expected local Studio evidence'}
    $relative=$from.MakeRelativeUri($uri).OriginalString
    if($relative -match '^[A-Za-z]:' -or $relative.StartsWith('/')){$relative=$uri.AbsoluteUri}
    return ConvertTo-InputHtml $relative
}

function New-InputReviewHtml($Verdict,$Cases,[string]$Directory) {
    $style=if($Verdict.ready){'pass'}else{'fail'}
    $status=if($Verdict.Contains('snapshotChanged') -and $Verdict.snapshotChanged){'快照已变更，请重新验收'}
        elseif($Verdict.ready){'本组通过'}else{'本组未通过'}
    $overall=if($Verdict.allReady){'全部分组通过'}else{'整份清单尚未通过'}
    $results=@{}
    $accepted=@{}
    foreach($entry in $Verdict.passed){$accepted[$entry.proof]=$entry}
    foreach($entry in $Verdict.failed){$results[$entry.proof]=$entry}
    $group=ConvertTo-InputHtml $Verdict.group
    $body=[Text.StringBuilder]::new()
    [void]$body.AppendLine(@"
<header><div><small>BLACKENGINE PM　/　原生输入验收</small><h1>$group</h1></div>
<nav><a href="acceptance.json">验收数据</a><a href="results.tsv">结果表</a></nav></header>
<section class="summary $style"><b>$status</b><span>通过 $($Verdict.passed.Count) / $($Cases.Count)</span>
<span>失败 $($Verdict.failed.Count)</span><p>$overall</p></section>
<main>
"@)
    $i=0
    foreach($item in $Cases){
        $i++
        $proof="case-$i.json"
        $failed=$results[$proof]
        $match=$accepted[$proof]
        $state=if(!$failed -and $item.ok -and $match -and $match.task -ceq $item.task -and
            $match.case -ceq $item.case -and $match.frame_hash -ceq $item.frame_hash){'pass'}else{'fail'}
        $badge=if($state -eq 'pass'){'通过'}else{'未通过'}
        $name=ConvertTo-InputHtml $item.case
        $task=ConvertTo-InputHtml $item.task
        [void]$body.AppendLine(@"
<article class="$state"><div class="row"><small>$i　/　$task</small><b>$badge</b></div><h2>$name</h2>
"@)
        $link=''
        if($item.reason -eq 'runner_error'){
            [void]$body.AppendLine('<p class="issue">执行器未取得完整证据，请检查用例数据。</p>')
        }else{
            $url=Get-InputReviewLink $Directory $item.html
            $frame=Get-InputReviewLink $Directory $item.lastFrame
            $link="<a href=""$url"">逐步回放</a>"
            [void]$body.AppendLine(@"
<a class="shot" href="$url"><img loading="lazy" src="$frame" alt="$task / $name 最后一帧"></a>
<p>断言 $($item.checks)　截图 $($item.imageSha256.Count)　帧摘要 <code>$(ConvertTo-InputHtml $item.frame_hash)</code></p>
"@)
            if($failed -and $failed.reason -eq 'frame_mismatch'){
                [void]$body.AppendLine("<p class=""issue"">参考帧不匹配 · 预期 $(ConvertTo-InputHtml $failed.expected) · 实测 $(ConvertTo-InputHtml $item.frame_hash)</p>")
            }elseif(!$item.ok){
                [void]$body.AppendLine("<p class=""issue"">第 $($item.failedStep) 步 · $(ConvertTo-InputHtml $item.reason) · 实测 $(ConvertTo-InputHtml $item.observed)</p>")
            }
        }
        [void]$body.AppendLine("<footer>$link<a href=""$proof"">用例数据</a></footer></article>")
    }
    [void]$body.AppendLine(@"
</main>
<details><summary>版本与验收快照</summary>
<p>步骤 <code>$(ConvertTo-InputHtml $Verdict.version)</code></p>
<p>看板 <code>$(ConvertTo-InputHtml $Verdict.revision)</code></p>
<p>清单 <code>$(ConvertTo-InputHtml $Verdict.planRevision)</code></p></details>
"@)
    $template=[IO.File]::ReadAllText("$PSScriptRoot/ui/input-acceptance.html")
    return $template.Replace('<!--review-->',$body.ToString())
}
