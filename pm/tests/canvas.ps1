#requires -Version 7.7
# One disposable board with two cases on the checked-in Station artwork.
param([switch]$Mismatch)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=(Get-Item -LiteralPath "$PSScriptRoot/../..").FullName
. "$root/scripts/guard.ps1"
. "$root/editor/tools/canvas-plan.ps1"
$lease=New-BeRunCache
try{
    $project=$lease.FullName
    $dir=[IO.Directory]::CreateDirectory("$project/Editor").FullName
    $output="$root/build/canvas-plan-$([guid]::NewGuid().ToString('N'))"
    $asset="$root/examples/preview/Station.canvas"
    $steps="$root/pm/examples/station.steps.tsv"
    $version=Get-CanvasDigest ([Text.Encoding]::ASCII.GetBytes((Get-CanvasDigest ([IO.File]::ReadAllBytes($asset)))+(Get-CanvasDigest ([IO.File]::ReadAllBytes($steps)))))
    $board="BEPROD1`ntask`tmenu`tdesign`tAda`tMain Menu`t2026-01-01`t2026-01-02`tdoing`t`t`ndetail`tmenu`tprogress`t42"
    [IO.File]::WriteAllText("$dir/production.tsv",$board)
    $hash=if($Mismatch){'1'}else{'6940184152721403'}
    [IO.File]::WriteAllText("$dir/acceptance.tsv","BEACCEPT1`t$version`ncase`tui`tmenu`tselect`t$hash`ncase`tui`tmenu`tedit`t-")
    "Canvas evidence $output"
    $before=(Get-FileHash -LiteralPath $asset).Hash
    try {
        & "$root/editor/tools/test-editor-contract.ps1" -PlanProject $project -PlanGroup ui -CanvasAsset $asset -CanvasSteps $steps -TraceDir $output
        if($Mismatch){throw 'Expected a failed group'}
    } catch {
        if(!$Mismatch -or $_.Exception.Message -notlike 'Canvas acceptance failed*'){throw}
    }
    $status=Get-Content -LiteralPath "$output/acceptance.json" -Raw | ConvertFrom-Json
    if($status.ready -eq [bool]$Mismatch -or $status.pending.Count -or
        ($Mismatch -and ($status.failed.Count -ne 1 -or $status.failed[0].reason -cne 'frame_mismatch'))){
        throw 'Wrong group verdict'
    }
    if((Get-FileHash -LiteralPath $asset).Hash -cne $before -or [IO.File]::ReadAllText("$dir/production.tsv") -cne $board){
        throw 'Canvas test changed project data'
    }
    foreach($index in 1,2){
        $detail=Get-Content -LiteralPath "$output/case-$index.json" -Raw | ConvertFrom-Json
        if($detail.state.failedStep -or $detail.state.checks -lt 3 -or
            $detail.imageSHA256 -cne (Get-FileHash -LiteralPath "$output/case-$index.png").Hash){
            throw 'Unverified case evidence'
        }
    }
    'PASS canvas plan and visual evidence'
}finally{Close-BeRunCache $lease}
