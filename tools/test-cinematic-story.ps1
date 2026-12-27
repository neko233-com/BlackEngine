#requires -Version 7.7
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
. "$root/scripts/guard.ps1"
$be=Join-Path $PSScriptRoot 'be.ps1'
$lesson=Join-Path $root 'examples/cinematic-lessons/signal-pursuit/main.cinematic.json'

function Story([string[]]$Arguments){
    & $be cinematic story $lesson @Arguments | ConvertFrom-Json -AsHashtable
}

$held=Story @()
if(!$held.waiting -or $held.finished -or $held.ms -ne 3000 -or ($held.route -join ',') -cne 'approach'){
    throw 'An undecided performance must hold its authored beat'
}
$blocked=Story @('intercept','420','target_visible=0')
if(!$blocked.waiting -or !$blocked.posted -or $blocked.cueCount -ne $held.cueCount){
    throw 'An unsatisfied gameplay condition must keep the beat and avoid duplicate cues'
}
$intercept=Story @('intercept','420','target_visible=1','actor_x_mm=800')
$ids=@($intercept.cues | ForEach-Object id)
if(!$intercept.finished -or ($intercept.route -join ',') -cne 'approach,intercept,return' -or
    ($ids -join ',') -cne 'frame-the-drone,request-squad-decision,intercept-started,lock-intercept-view,show-exit,release-to-gameplay'){
    throw 'Intercept path or gameplay cue order differs'
}
if([Math]::Abs($intercept.eye[0]-$intercept.authoredEye[0]-0.8) -gt 0.000001){
    throw 'Runtime actor translation did not reach the camera'
}
$observe=Story @('observe','420')
if(!$observe.finished -or ($observe.route -join ',') -cne 'approach,observe,return' -or
    @($observe.cues | ForEach-Object id) -ccontains 'intercept-started'){
    throw 'Observation path ran part of the chase'
}
if($observe.simulationMs -ge $intercept.simulationMs){
    throw 'The shorter observation route spent time playing a skipped range'
}
$draft=New-BeRunCache
try{
    $draftTimeline=Join-Path $draft.FullName 'outline.cinematic.json'
    [IO.File]::Copy($lesson,$draftTimeline)
    [IO.File]::Copy((Join-Path (Split-Path -Parent $lesson) 'main.director.json'),(Join-Path $draft.FullName 'outline.director.json'))
    $repeat=& $be cinematic story $draftTimeline intercept 420 target_visible=1 actor_x_mm=800 | ConvertFrom-Json -AsHashtable
}finally{Close-BeRunCache $draft}
if(($repeat | ConvertTo-Json -Depth 12 -Compress) -cne ($intercept | ConvertTo-Json -Depth 12 -Compress)){
    throw 'An identical input trace produced a different performance'
}
[ordered]@{
    ok=$true; heldMs=$held.ms; interceptMs=$intercept.simulationMs; observeMs=$observe.simulationMs
    cues=$intercept.cueCount; actorDelta=$intercept.eye[0]-$intercept.authoredEye[0]
} | ConvertTo-Json -Compress
