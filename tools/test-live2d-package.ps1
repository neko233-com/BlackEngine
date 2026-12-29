#requires -Version 7.7
# Disposable opt-in and strip proof. The synthetic moc is not a Cubism model.
param([switch]$Web)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
$engine=Split-Path $PSScriptRoot
$be="$PSScriptRoot/be.ps1"
$run=New-BeRunCache
function Assert-Case([bool]$ok,[string]$msg){if(!$ok){throw $msg}}
function State([string]$Mode){& $be package $Mode $game live2d | ConvertFrom-Json}
function Build-Web([bool]$Expected) {
    & "$PSScriptRoot/player.ps1" web -Project $game -OutDir $webFolder | Out-Null
    foreach($file in 'live2d.mjs','be-live2d.bin','be-live2d-core.mjs','be-live2d-LICENSE.txt'){
        Assert-Case ([IO.File]::Exists("$webFolder/$file") -eq $Expected) "$file presence"
    }
}
try{
    $game="$($run.FullName)/Local Game"
    $webFolder="$($run.FullName)/web"
    & "$PSScriptRoot/templates.ps1" -Action Create -Id demo2d -ScenePreset gameplay -Project $game | Out-Null
    $identity=Get-BeSha256File "$game/blackengine.project.json"
    $before=Get-BeSha256File "$game/wang.toml"
    $original=[IO.File]::ReadAllText("$game/src/gameplay.wang")
    $default=State status
    Assert-Case (!$default.enabled -and !$default.defaultEnabled -and !$default.changed -and ![IO.Path]::Exists("$game/vendor")) 'Live2D not opt-in'
    $fixture=Invoke-BeProcess (Get-Wang) @('run',"$engine/tests/Live2DInspect.test.wang") 45 -SlotWaitSeconds 30|ConvertFrom-Json
    $folder=[IO.Directory]::CreateDirectory("$game/assets/kite").FullName
    $model='assets/kite/kite.model3.json'
    [IO.File]::WriteAllText("$game/$model",'{"Version":3,"FileReferences":{"Moc":"kite.moc3","Textures":["cloth.png"],"Expressions":[{"Name":"Wind","File":"wind.exp3.json"}],"Motions":{"Idle":[{"File":"idle.motion3.json"}]}}}')
    [IO.File]::WriteAllText("$folder/idle.motion3.json",$fixture.track)
    [IO.File]::WriteAllText("$folder/wind.exp3.json",$fixture.expression)
    [IO.File]::WriteAllBytes("$folder/cloth.png",[Convert]::FromHexString($fixture.png))
    [IO.File]::WriteAllText("$folder/kite.moc3",'MOC3-inert-test')
    [IO.File]::WriteAllText("$folder/unlisted.txt",'must not be copied')
    if($Web){Build-Web $false}
    $enabled=& $be package enable $game live2d --model $model | ConvertFrom-Json
    Assert-Case ($enabled.enabled -and $enabled.changed -and $enabled.model -ceq $model) 'Could not select the model'
    $stamp=[IO.File]::GetLastWriteTimeUtc("$game/wang.toml")
    $same=State enable
    Assert-Case (!$same.changed -and $stamp -eq [IO.File]::GetLastWriteTimeUtc("$game/wang.toml")) 'Unchanged package was rewritten'
    $verified=& $be package verify $game | ConvertFrom-Json
    Assert-Case ($verified.ok -and $verified.lockVerified) 'Package verification'
    $probe=@'
import live2d;
@Version("1")
fn main(){
    const s=live2d.Parameters();
    Assert(s.Set("Face.X",3.0) && s.Get("Face.X")==3.0);
    Io.Println("LIVE_OK");
}
'@
    [IO.File]::WriteAllText("$game/test-live2d.wang",$probe)
    Push-Location $game
    try{
        $loaded=Invoke-BeProcess (Get-Wang) @('run','test-live2d.wang') 60 -SlotWaitSeconds 30
        Assert-Case ($loaded -ceq 'LIVE_OK') 'Local project did not load built-in Live2D'
    }finally{Pop-Location}
    $stage=[IO.Directory]::CreateDirectory("$($run.FullName)/media").FullName
    $report=& "$PSScriptRoot/live2d-asset.ps1" -Project $game -Asset $model -SampleMs 500 -WebStage $stage|ConvertFrom-Json
    $data=[IO.File]::ReadAllBytes("$stage/be-live2d.bin")
    $header=[Text.Encoding]::UTF8.GetString($data,8,[BitConverter]::ToInt32($data,4))|ConvertFrom-Json
    Assert-Case ($header.files.Count -eq 5 -and $header.files.name -cnotcontains 'unlisted.txt' -and $report.motions[0].values[0].value -eq 4) 'Unexpected Live2D payload'
    $entry="$game/src/gameplay.wang"
    $modified="import live2d;`n"+$original.Replace('const p = self;', 'const p = self;const params=live2d.Parameters(); Assert(params.Set("Test",1.0));')
    [IO.File]::WriteAllText($entry,$modified)
    $opts=@{Source=$game;Action='Build';Platform='web';Out="$($run.FullName)/wbc"}
    $active=& "$PSScriptRoot/build-wanglib.ps1" @opts |ConvertFrom-Json
    Assert-Case (@($active.compiled -clike 'vendor/BlackEngine-Live2D/src/*').Count -eq 2) 'Missing Live2D in active archive'
    if($Web){Build-Web $true}
    [IO.File]::WriteAllText($entry,$original)
    $opts.Out="$($run.FullName)/unused"
    $unused=& "$PSScriptRoot/build-wanglib.ps1" @opts |ConvertFrom-Json
    Assert-Case (!($unused.compiled -clike '*Live2D*')) 'Unused library retained'
    $file="$game/vendor/BlackEngine-Live2D/src/Document.wang"
    [IO.File]::AppendAllText($file,'// unexpected')
    $blocked=$false
    try{$null=State disable}catch{$blocked=$_.Exception.Message.Contains('differs from the built-in')}
    Assert-Case ($blocked -and [IO.File]::Exists($file)) 'Changed vendor files not preserved'
    [IO.File]::Copy("$engine/packages/BlackEngine-Live2D/src/Document.wang",$file,$true)
    $off=State disable
    Assert-Case (!$off.enabled -and $off.changed -and !(State disable).changed -and
        (Get-BeSha256File "$game/wang.toml") -ceq $before -and (Get-BeSha256File "$game/blackengine.project.json") -ceq $identity -and
        ![IO.Path]::Exists("$game/wang.lock") -and ![IO.Path]::Exists("$game/vendor/BlackEngine-Live2D") -and [IO.File]::Exists("$game/$model")) 'Disable lost project data'
    if($Web){Build-Web $false}
    [ordered]@{ok=$true;defaultEnabled=$false;selectedFiles=$header.files.Count;archiveModules=2;unusedModules=0;preservedEdits=$blocked;web=$Web.IsPresent}|ConvertTo-Json -Compress
}finally{Close-BeRunCache $run}
