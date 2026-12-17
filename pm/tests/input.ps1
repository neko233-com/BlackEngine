#requires -Version 7.7
# Real native input run, disposable PM board. No editor or project scripts.
param([switch]$Mismatch,[switch]$FrameMismatch)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
if($Mismatch -and $FrameMismatch){throw 'Select one intentional failure per run'}
$root=(Get-Item -LiteralPath "$PSScriptRoot/../..").FullName
. "$root/scripts/guard.ps1"
$script=Join-Path $root 'pm/input.ps1'
$lease=New-BeRunCache
try{
    $dir=$lease.FullName
    $project=Join-Path $dir 'demo'
    $editor=[IO.Directory]::CreateDirectory("$project/Editor").FullName
    $steps="$dir/group.tsv"
    $sample=[IO.File]::ReadAllText("$root/pm/examples/input.steps.tsv").Replace("`r`n","`n")
    if($Mismatch){$sample=$sample.Replace("capture`nexpect`tquery`tSolan","capture`nexpect`tquery`tExpectedFailure")}
    # Deliberately retain CRLF and a final newline for the raw version.
    $sample=$sample.TrimEnd([char]10).Replace("`n","`r`n")+"`r`n"
    [IO.File]::WriteAllText($steps,$sample)
    $version=& $script -Steps $steps -VersionOnly
    if($version -cne (Get-FileHash -LiteralPath $steps).Hash.ToLowerInvariant()){
        throw 'The version must cover the unmodified grouped TSV'
    }
    $board="BEPROD1`ntask`tmenu`tdesign`tAda`tMain Menu`t2026-01-01`t2026-01-02`tdoing`t`t`ndetail`tmenu`tprogress`t42"
    $expected=if($FrameMismatch){'-1'}else{'-'}
    $plan="BEACCEPT1`t$version`ncase`tui`tmenu`tedit`t$expected`ncase`tui`tmenu`time`t-`ncase`tui`tmenu`tlayout`t-"
    [IO.File]::WriteAllText("$editor/production.tsv",$board)
    [IO.File]::WriteAllText("$editor/acceptance.tsv",$plan)

    # Rejections do not build the Studio or execute text from a case.
    foreach($bad in @(
        "case`tmenu`tx`nexpect`tempty`ttrue",
        "case`tmenu`tx`nexpect`tempty`ttrue`ncapture",
        "case`tmenu`tx`nrun`tnever`ncapture`nexpect`tempty`ttrue",
        "case`tmenu`tx`ncapture`nexpect`tempty`ttrue`ncase`tmenu`tx`ncapture`nexpect`tempty`ttrue"
    )){
        [IO.File]::WriteAllText("$dir/bad.tsv",$bad)
        $rejected=$false
        try{& $script -Steps "$dir/bad.tsv" -VersionOnly | Out-Null}catch{$rejected=$true}
        if(!$rejected){throw 'Malformed grouped steps were accepted'}
    }
    $output=Join-Path $root ('build/input-plan-'+[guid]::NewGuid().ToString('N'))
    $options=@{Project=$project;Group='ui';Steps=$steps;Output=$output}
    [IO.File]::WriteAllText($steps,$sample.Replace("`r`n","`n"))
    try{
        & $script @options | Out-Null
        throw 'Unreviewed line ending change was accepted'
    }catch{
        if($_.Exception.Message -notlike 'Review the PM snapshot*'){throw}
    }
    if([IO.Path]::Exists($output)){throw 'Version rejection left evidence'}
    [IO.File]::WriteAllText($steps,$sample)

    "Studio input evidence $output"
    $negative=$Mismatch -or $FrameMismatch
    try{
        & $script @options
        if($negative){throw 'Expected the PM group to fail'}
    }catch{
        if(!$negative -or $_.Exception.Message -notlike 'Studio input acceptance failed*'){throw}
    }
    $report=Get-Content -LiteralPath "$output/acceptance.json" -Raw | ConvertFrom-Json -AsHashtable
    if(!$report.ok -or $report.version -cne $version -or $report.ready -ne !$negative -or
       $report.pending.Count -or $report.failed.Count -ne [int]$negative -or $report.passed.Count -ne (3-[int]$negative)){
        throw 'Unexpected acceptance verdict'
    }
    if($negative){
        $reason=if($FrameMismatch){'frame_mismatch'}else{'failed'}
        if($report.failed[0].case -cne 'edit' -or $report.failed[0].reason -cne $reason -or
           $report.passed[0].case -cne 'ime' -or $report.passed[1].case -cne 'layout'){throw 'One failure masked another case'}
    }
    $html=[IO.File]::ReadAllText("$output/index.html")
    $shots=[regex]::Matches($html,'<a class="shot" href="([^"]+)"><img loading="lazy" src="([^"]+)"')
    if($shots.Count -ne 3 -or $html -match '<script|<!--review-->' -or
       ([regex]::Matches($html,'<article class="fail">')).Count -ne [int]$negative -or
       !$html.Contains("通过 $(3-[int]$negative) / 3") -or
       ($FrameMismatch -and !$html.Contains('参考帧不匹配 · 预期 -1 · 实测')) -or
       ($Mismatch -and !$html.Contains('第 12 步 · expectation_failed · 实测 Solan'))){
        throw 'Grouped HTML lost the PM outcome or failure explanation'
    }
    $lines=[IO.File]::ReadAllLines("$output/results.tsv")
    if($lines.Length -ne 4 -or $lines[0] -cne "BECHECK1`t$version`t$($report.revision)`t$($report.planRevision)"){
        throw 'Results lost their initial PM snapshot'
    }
    foreach($i in 1,2,3){
        $detail=Get-Content -Raw -LiteralPath "$output/case-$i.json" | ConvertFrom-Json -AsHashtable
        $r=Get-Content -Raw -LiteralPath $detail.report | ConvertFrom-Json -AsHashtable -Depth 12
        if(!$r.closed -or $r.planSha256 -cne $detail.planSha256 -or $detail.version -cne $version -or
           $detail.reportSha256 -cne (Get-FileHash -LiteralPath $detail.report).Hash.ToLowerInvariant() -or
           !(Test-Path -LiteralPath $detail.html -PathType Leaf) -or $detail.ok -ne $r.ok -or
           $detail.runnerSha256 -cnotmatch '^[a-f0-9]{64}$'){throw 'Missing case evidence'}
        if($Mismatch -and $i -eq 1 -and ($r.ok -or $r.failedStep -ne 12 -or
           $r.reason -cne 'expectation_failed' -or $r.observed -cne 'Solan')){
            throw 'First assertion failure lost its observed query or step'
        }
        if($i -eq 3 -and (!$r.ok -or $r.trace[5].gesture -cne 'split' -or $r.trace[5].sidebar -ne 315 -or
            $r.trace[-1].sidebar -ne 215 -or $r.trace[-1].tab -cne 'Lighting')){
            throw 'Workspace case lost its captured preview or rollback'
        }
        $folder=Split-Path -Parent $detail.report
        $hashes=@(foreach($name in $r.frames){(Get-FileHash -LiteralPath "$folder/$name").Hash.ToLowerInvariant()})
        $digest=[Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData([Text.Encoding]::ASCII.GetBytes(($hashes -join ''))))
        $short=[Convert]::ToInt64($digest.Substring(0,15),16).ToString([Globalization.CultureInfo]::InvariantCulture)
        $shot=$shots[$i-1].Groups
        $target=[IO.Path]::GetFullPath($shot[1].Value,$output)
        $png=[IO.Path]::GetFullPath($shot[2].Value,$output)
        if($target -cne $detail.html -or $png -cne (Join-Path (Split-Path $detail.report) $r.frames[-1]) -or
           !$html.Contains("href=""case-$i.json""") -or !$html.Contains("<code>$short</code>")){
            throw "Grouped HTML points to the wrong case or image $i"
        }
        $parts=$lines[$i].Split([char]9)
        if(!$hashes.Count -or $detail.framesSha256 -cne $digest -or ($detail.imageSha256 -join '') -cne ($hashes -join '') -or
           $detail.frame_hash -cne $short -or $parts[5] -cne $short -or $parts[6] -cne "case-$i.json"){
            throw 'Frame evidence does not reconcile'
        }
    }
    if([IO.File]::ReadAllText("$editor/production.tsv") -cne $board -or
       [IO.File]::ReadAllText("$editor/acceptance.tsv") -cne $plan -or [IO.File]::ReadAllText($steps) -cne $sample){
        throw 'Input validation changed project data'
    }
    . "$PSScriptRoot/../input-review.ps1"
    $report.snapshotChanged=$true
    $report.ready=$false
    $report.allReady=$false
    $detail.ok=$false
    $detail.observed='<script>user input</script>'
    $detail.reason='expectation_failed'
    $detail.lastFrame=$png
    $report.failed=@()
    $example=New-InputReviewHtml $report @($detail) $output
    if($example.Contains('<script>') -or !$example.Contains('&lt;script&gt;') -or
       !$example.Contains('快照已变更') -or !$example.Contains('整份清单尚未通过')){
        throw 'Review must escape input and warn on stale snapshots'
    }
    $detail.reason='runner_error'
    $example=New-InputReviewHtml $report @($detail) $output
    if($example.Contains('<img') -or !$example.Contains('执行器未取得完整证据')){
        throw 'Runner errors must not show a screenshot'
    }
    'PASS Studio input acceptance, independent cases, PM verdict, ordered PNG digests and offline overview'
}finally{Close-BeRunCache $lease}
