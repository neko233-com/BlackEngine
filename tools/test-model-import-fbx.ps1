#requires -Version 7.7
$ErrorActionPreference='Stop'
. "$PSScriptRoot/wang.ps1"
$root=Split-Path -Parent $PSScriptRoot
$wang=Get-Wang
$run=New-BeRunCache
try {
    $work=$run.FullName
    $entry=Join-Path $work 'fixture.wang'
    $fixture=[IO.Path]::GetRelativePath($work,"$root/tests/FbxPreviewFixture.wang").Replace('\','/')
    $source=@"
import fs;
import "$fixture" as fixture;
@Version("1")
fn main(){
    fs.write_byte_buf("model.fbx",fixture.File(true,0));
    fs.write_byte_buf("motion.fbx",fixture.File(false,1));
    fs.write_byte_buf("multiple.fbx",fixture.File(false,2));
}
"@
    [IO.File]::WriteAllText($entry,$source)
    Push-Location -LiteralPath $work
    try { Invoke-BeProcess $wang @('run',$entry) 60 -SlotWaitSeconds 30 | Out-Null }
    finally { Pop-Location }
    $modelBefore=Get-BeSha256File "$work/model.fbx"
    $clipBefore=Get-BeSha256File "$work/motion.fbx"
    $tool="$PSScriptRoot/model-import-fbx.ps1"
    $check=& $tool -Model "$work/model.fbx" | ConvertFrom-Json
    if (!$check.ok -or $check.poseSampled -or $check.vertices -ne 3) { throw 'Static FBX inventory produced an invalid pose' }
    $clip=& $tool -Model "$work/model.fbx" -Motion "$work/motion.fbx" -SampleSeconds 0.5 | ConvertFrom-Json
    if (!$clip.poseSampled -or $clip.clipName -cne 'Slide X' -or $clip.durationSeconds -ne 1 -or $clip.firstPoseVertex.x -ne 1 -or
        $clip.modelSha256 -cne $modelBefore -or $clip.motionSha256 -cne $clipBefore) { throw 'Native FBX clip sample differed' }
    try {
        & $tool -Model "$work/model.fbx" -Motion "$work/multiple.fbx" | Out-Null
        throw 'Accepted more than one FBX animation stack'
    } catch { if (!$_.Exception.Message.Contains('one animation stack')) { throw } }
    if ((Get-BeSha256File "$work/model.fbx") -cne $modelBefore -or (Get-BeSha256File "$work/motion.fbx") -cne $clipBefore -or
        [IO.File]::Exists("$work/model.fbx.meta") -or [IO.File]::Exists("$work/motion.fbx.meta")) { throw 'FBX preflight changed source assets' }
    [ordered]@{ok=$true;binaryFbx=7400;vertices=$clip.vertices;clip=$clip.clipName;durationSeconds=$clip.durationSeconds;
        sampleSeconds=$clip.sampleSeconds;firstPoseX=$clip.firstPoseVertex.x;sourceUnchanged=$true} | ConvertTo-Json -Compress
} finally { Close-BeRunCache $run }
