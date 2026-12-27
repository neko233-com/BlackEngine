#requires -Version 7.7
param([Parameter(Mandatory)][string]$Jdk)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
. "$root/scripts/guard.ps1"
$run=New-BeRunCache
$signer=[Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
try{
    $work=$run.FullName
    $project="$work/game"
    $null=& "$root/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $project `
        -ApplicationId 'com.blackengine.androidverify'
    $null=& "$root/tools/cinematic.ps1" import signal-pursuit $project
    $post='{"format":"be.post/1","enabled":true,"brightness":12,"contrast":256,"saturation":256,"vignette_strength":0,"vignette_radius":256,"bloom_threshold":190,"bloom_strength":0,"tonemap":false}'
    [IO.File]::WriteAllText("$project/assets/post.json",$post)
    [IO.File]::WriteAllBytes("$work/public.der",$signer.ExportSubjectPublicKeyInfo())
    $timeline='assets/cinematics/signal-pursuit/main.cinematic.json'
    foreach($revision in 1,2){
        $null=& "$root/tools/publish-presentation.ps1" -Project $project -Timeline $timeline -Signer $signer `
            -Version $revision -Channel main -OutDir "$work/v$revision"
    }
    $extension=$IsWindows ? '.exe' : ''
    Invoke-BeProcess "$Jdk/bin/javac$extension" @('--release','17','-d',$work,
        "$PSScriptRoot/PlayerBehavior.java","$PSScriptRoot/UpdateManifest.java","$PSScriptRoot/PresentationFeed.java",
        "$PSScriptRoot/tests/PresentationFeedTest.java") 60 -SlotWaitSeconds 30
    Invoke-BeProcess "$Jdk/bin/java$extension" @('-cp',$work,'com.blackengine.player.PresentationFeedTest',$work) 30 -SlotWaitSeconds 30
}finally{$signer.Dispose();Close-BeRunCache $run}
