#requires -Version 7.7
# Local QA only. No example art or runtime code is copied to the distribution.
[CmdletBinding()]
param([string]$SampleRoot,[switch]$FetchSample,[string]$Evidence,[switch]$Headless)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
$engine=Split-Path $PSScriptRoot
$be="$PSScriptRoot/be.ps1"
$compiler=Get-Wang
if([bool]$SampleRoot -eq $FetchSample.IsPresent){throw 'Select -FetchSample or -SampleRoot PATH'}
if(!$Evidence){$Evidence="$engine/build/shots/spine-$([guid]::NewGuid().ToString('N'))"}
if([IO.Path]::Exists($Evidence)){throw 'Expected a fresh evidence folder'}
$proof=[IO.Directory]::CreateDirectory($Evidence).FullName
$lease=New-BeRunCache
try{
    $source=[IO.Directory]::CreateDirectory("$($lease.FullName)/source").FullName
    $digests=[ordered]@{
        'mix-and-match-pro.json'='9460fc8b603e2a8ca722f3aa140c3f21c6878194b9424c4f0b22a7758f6cd327'
        'mix-and-match-pro.skel'='d4e522ac8a2940a45a75eb1aa03ae476ef43d94381ae70829c4a9bfee742a8b4'
        'mix-and-match.atlas'='4692316d11bd4e6f1c1e4aad02ad5a6f2132af1be21d9c55459c57122de084dc'
        'mix-and-match.png'='3516b29d3afd64f0083ff95c50342abfca28f25f3ef9b770aaa46a5659e6ecdd'
    }
    foreach($name in $digests.Keys){
        $out="$source/$name"
        if($FetchSample){
            $url="https://raw.githubusercontent.com/EsotericSoftware/spine-runtimes/0cc0803ea7003a51a1939b87262c8bedb4986494/examples/mix-and-match/export/$name"
            Invoke-WebRequest $url -OutFile $out -MaximumRetryCount 2
        }else{Copy-Item -LiteralPath "$SampleRoot/$name" $out}
        if((Get-BeSha256File $out) -cne $digests[$name]){throw "Wrong QA input $name"}
    }
    $game="$($lease.FullName)/Game"
    $null=& "$PSScriptRoot/templates.ps1" -Action Create -Id demo2d -Project $game -ScenePreset gameplay
    $j=& $be spine import $game "$source/mix-and-match-pro.json" --name Text --skin full-skins/boy |ConvertFrom-Json
    $b=& $be spine import $game "$source/mix-and-match.atlas" --name Binary --skin full-skins/girl --animation idle |ConvertFrom-Json
    if(!$j.imported -or !$b.imported -or $b.skeleton -cne 'assets/spine/Binary/model.skel'){throw 'Atlas resolution failed'}
    $before=(Get-Item "$game/assets/spine/Binary/model.skel").LastWriteTimeUtc
    $again=& $be spine import $game "$source/mix-and-match-pro.skel" --name Binary --skin full-skins/girl --animation idle |ConvertFrom-Json
    if($again.imported -or (Get-Item "$game/assets/spine/Binary/model.skel").LastWriteTimeUtc -ne $before){throw 'Repeated import rewrote an asset'}
    $unchanged=Get-BeSha256File "$game/spine.scene.json"
    [IO.File]::WriteAllText("$source/bad.atlas","../outside.png`nsize:32,32`nbad`nbounds:1,1,1,1`n")
    [IO.File]::WriteAllBytes("$source/short.skel",[byte[]]@(1,2,3))
    foreach($case in 'path','truncated','missing','unknown'){
        $rejected=$false
        try{
            switch($case){
                'path' {$null=& $be spine import $game "$source/mix-and-match-pro.json" --atlas "$source/bad.atlas" --name Bad}
                'truncated' {$null=& $be spine import $game "$source/short.skel" --atlas "$source/mix-and-match.atlas" --name Bad}
                'missing' {$null=& $be spine select $game Missing}
                'unknown' {$null=& $be spine select $game Text --animation not-a-timeline}
            }
        }catch{$rejected=$true}
        if(!$rejected -or [IO.Path]::Exists("$game/assets/spine/Bad") -or (Get-BeSha256File "$game/spine.scene.json") -cne $unchanged){throw "Invalid Spine import was not isolated: $case"}
    }
    Copy-Item "$PSScriptRoot/test-spine-game.wang.in" "$game/Probe.wang"
    Push-Location $game
    try{
        $bin=Invoke-BeBuildBin -Wang $compiler -Root $game -Entry Probe.wang -OutDir "$($lease.FullName)/bin" -RequireOwnership -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 240 -SlotWaitSeconds 30
        $report=Invoke-BeProcess $bin.Exe.FullName @() 90 -SlotWaitSeconds 30|ConvertFrom-Json -AsHashtable
        if(!$report.ok){throw 'Game proof failed'}
    }finally{Pop-Location}
    $hashes=[Collections.Generic.HashSet[string]]::new()
    if(!$Headless){
        foreach($case in 'idle','smile','blink','outfit','walk'){
            $settings=@('--sample','50','--mouth','0')
            if($case -eq 'smile'){$settings[3]='1'}
            if($case -eq 'blink'){$settings+=@('--expression','blink')}
            if($case -eq 'outfit'){$settings+=@('--skin','full-skins/boy')}
            if($case -eq 'walk'){$settings+=@('--animation','walk');$settings[1]='420'}
            $frame=& $be spine render $game "$proof/$case.png" @settings|ConvertFrom-Json
            if($frame.gpu.triangles -le 0 -or !$hashes.Add($frame.sha256)){throw "Unexpected pose $case"}
        }
        $null=& $be spine select $game Text --animation walk --skin full-skins/girl |ConvertFrom-Json
        $jsonFrame=& $be spine render $game "$proof/json.png" --sample 420 --mouth 0|ConvertFrom-Json
        if($jsonFrame.gpu.triangles -ne $frame.gpu.triangles){throw 'Triangle counts differ'}
        $preview=& $be spine preview $game --frames 120|ConvertFrom-Json
        if($preview.gpu.frames -ne 120){throw 'Short native preview'}
        $report.preview=$preview.gpu
    }
    $library="$game/src/be/spine/Runtime.wang"
    [IO.File]::AppendAllText($library,"`n// local edit`n")
    $saved=Get-BeSha256File $library
    $blocked=$false
    try{$null=& $be spine import $game "$source/mix-and-match-pro.skel" --name Other}
    catch{if($_.Exception.Message -notlike 'Preserved modified destination*'){throw};$blocked=$true}
    if(!$blocked -or (Get-BeSha256File $library) -cne $saved -or [IO.Path]::Exists("$game/assets/spine/Other")){throw 'Lost local edits'}
    $report.protected=$blocked;$report.distinct=$hashes.Count;$report.folder=$proof
    $report|ConvertTo-Json -Depth 6 -Compress
}finally{Close-BeRunCache $lease}
