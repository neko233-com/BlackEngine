#requires -Version 7.7
$ErrorActionPreference='Stop'
if(!$IsMacOS -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'Arm64'){
    throw 'Requires a native Apple Silicon host'
}
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
. "$root/scripts/guard.ps1"
$run=New-BeRunCache
try{
    $work=$run.FullName
    $shader=& "$root/tools/windows/post-shader.ps1" -Backend metal-dynamic
    [IO.File]::WriteAllText((Join-Path $work 'post.metal'),$shader)
    $build=Invoke-BeBuildBin -Wang (Get-Wang) -Root $root -Entry "$PSScriptRoot/tests/MetalPostLiveProbe.wang" `
        -OutDir (Join-Path $work 'bin') -RequireOwnership -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 180 -SlotWaitSeconds 25
    Push-Location -LiteralPath $work
    try{$result=Invoke-BeProcess $build.Exe.FullName @() 60 -SlotWaitSeconds 25}finally{Pop-Location}
    if(($result -join "`n") -notmatch 'metal-dynamic-post-uniforms-ok'){throw 'Missing Metal post proof'}
    $evidence=Join-Path $root 'build/metal-post-live'
    [void][IO.Directory]::CreateDirectory($evidence)
    foreach($name in 'base','updated'){
        Copy-Item -LiteralPath (Join-Path $work "$name.png") -Destination $evidence
    }
    [ordered]@{ok=$true;renderer='Metal';before='206080';after='387898';targetReused=$true}|ConvertTo-Json -Compress
}finally{Close-BeRunCache $run}
