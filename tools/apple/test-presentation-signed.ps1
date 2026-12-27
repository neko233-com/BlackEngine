#requires -Version 7.7
$ErrorActionPreference='Stop'
if(!$IsMacOS -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'Arm64'){
    throw 'Requires native macOS arm64'
}
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
. "$root/scripts/guard.ps1"
$run=New-BeRunCache
$curve=[Security.Cryptography.ECCurve+NamedCurves]::nistP256
$signer=$null;$other=$null
try{
    $signer=[Security.Cryptography.ECDsa]::Create($curve)
    $other=[Security.Cryptography.ECDsa]::Create($curve)
    $here=$run.FullName
    $project=Join-Path $here 'project'
    $feed=Join-Path $here 'feed'
    $null=& "$root/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $project -ApplicationId 'com.blackengine.validation'
    $null=& "$root/tools/cinematic.ps1" import signal-pursuit $project
    $post='{"format":"be.post/1","enabled":true,"brightness":12,"contrast":300,"saturation":208,"vignette_strength":112,"vignette_radius":120,"bloom_threshold":164,"bloom_strength":96,"tonemap":true}'
    [IO.File]::WriteAllText((Join-Path $project 'assets/post.json'),$post)
    [IO.File]::WriteAllBytes((Join-Path $here 'publisher.der'),$signer.ExportSubjectPublicKeyInfo())
    [IO.File]::WriteAllBytes((Join-Path $here 'other.der'),$other.ExportSubjectPublicKeyInfo())
    $null=& "$root/tools/publish-presentation.ps1" -Project $project -Timeline 'assets/cinematics/signal-pursuit/main.cinematic.json' -Signer $signer -Version 1 -Channel main -OutDir $feed
    $build=Invoke-BeBuildBin -Wang (Get-Wang) -Root $root -Entry "$root/tests/ApplePresentationProbe.wang" `
        -OutDir (Join-Path $here 'bin') -RequireOwnership -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 180 -SlotWaitSeconds 25
    Push-Location -LiteralPath $here
    try{Invoke-BeProcess $build.Exe.FullName @() 60 -SlotWaitSeconds 25}finally{Pop-Location}
}finally{
    if($other){$other.Dispose()};if($signer){$signer.Dispose()}
    Close-BeRunCache $run
}
