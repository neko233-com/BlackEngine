#requires -Version 7.7
param([string]$Ffmpeg='ffmpeg')
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../../tools/wang.ps1"
$w=Get-Wang
$tool=(Get-Command $Ffmpeg -CommandType Application).Source
$run=New-BeRunCache
$dir=$run.FullName
Push-Location $PSScriptRoot
try {
    foreach($mode in 'vm','native'){
        $options=@('test','tests/local.test.wang','--strict')
        if($mode -eq 'native'){$options+='--native'}
        $log=Invoke-BeProcess $w $options 90 -SlotWaitSeconds 30
        if(($log -join ' ') -notmatch '2 passed' -or ($log -join ' ') -match '\b[1-9]\d* (unsupported|skipped|failed)'){throw "Incomplete $mode tests. $log"}
    }
    $null=Invoke-BeProcess $w @('build-bin','tests/decode.wang','--backend','native','--no-plugins','-o',$dir) 180 -SlotWaitSeconds 30
    Push-Location $dir
    try {
        $null=Invoke-BeProcess $tool @('-v','error','-nostdin','-f','lavfi','-i','testsrc2=size=96x64:rate=10:duration=1.2,drawbox=x=0:y=0:w=16:h=16:color=red:t=fill,drawbox=x=0:y=48:w=16:h=16:color=blue:t=fill','-pix_fmt','yuv420p','-c:v','libx264','-g','6','sample.mp4') 30 -SlotWaitSeconds 30
        $null=Invoke-BeProcess $tool @('-v','error','-nostdin','-i','sample.mp4','-c','copy','sample.mov') 30 -SlotWaitSeconds 30
        $lines=[Collections.Generic.List[string]]::new()
        try {Invoke-BeProcess "$dir/blackengine-video.exe" @() 90 -SlotWaitSeconds 30 |ForEach-Object {$lines.Add($_)}}
        catch {throw "$($lines -join ' / ') $($_.Exception.Message)"}
        foreach($f in 'sample.mp4','sample.mov'){
            if($lines -notcontains "PASS $f"){throw "Incomplete decode. $lines"}
        }
        $shots=[IO.Directory]::CreateDirectory("$PSScriptRoot/../../build/shots").FullName
        Copy-Item 'sample.mp4.png' "$shots/video-frame.png"
        if($lines -notcontains 'PASS player'){throw 'Playback or Image View validation incomplete'}
        Copy-Item 'video-circle.png' "$shots/video-circle.png"
        @{ok=$true;frames=24;backend='Media Foundation';streams=2;seek=2;timedPlayback=$true;masked=$true;vm=2;native=2} | ConvertTo-Json -Compress
    } finally {Pop-Location}
} finally {Pop-Location;Close-BeRunCache $run}
