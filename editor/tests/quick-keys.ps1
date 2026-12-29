#requires -Version 7.7
param([switch]$InlineGizmos)
$ErrorActionPreference='Stop'
$engine=[IO.Path]::GetFullPath("$PSScriptRoot/../..")
. "$engine/editor/tools/resolve-compiler.ps1"
. "$engine/tools/resolve-gui.ps1"
. "$engine/scripts/bmp.ps1"
$wang=Resolve-EditorCompiler
$gui=Get-BeGuiRoot
$run=New-BeRunCache
$previous=$env:LOCALAPPDATA
try {
    $project="$($run.FullName)/demo3d"
    $env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$($run.FullName)/profile").FullName
    & "$engine/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $project | Out-Null
    [IO.File]::WriteAllText("$project/.quick-keys-qa",'test')
    $scene=Get-Content -Raw "$PSScriptRoot/headless/main.scene" | ConvertFrom-Json
    $scene.camera.target=@(0,0,0)
    $scene.camera.eye=@(0,0,6)
    $scene.nodes=@($scene.nodes[0])
    $scene.nodes[0].position=@(0,0,0)
    $scene.nodes[0].scale=@(1,1,1)
    $scene.nodes+=@(
        @{id=6;name='Moving';actor=1;mesh='cube';rgb='31B385';position=@(10,0,2);scale=@(1,1,1)}
        @{id=5;name='Moving UI';actor=2;mesh='empty';ui=@('RectTransform','Image');position=@(-500,0,0);scale=@(1,1,1)}
    )
    # Only the running project moves the green mesh and the third UI into
    # the center. A pick using the edit scene or slot preview must fail.
    $code=Get-Content -LiteralPath "$project/src/gameplay.wang" -Raw
    $code='import "GameObject.wang" as go;'+[Environment]::NewLine+'import "Component.wang" as component;'+[Environment]::NewLine+$code
    $code='import "core/Debug.wang" as Debug;'+[Environment]::NewLine+'import "game/SkillIndicator.wang" as skill;'+[Environment]::NewLine+$code
    $code=$code.Replace('pub class Session {','pub class Session { debug:Debug.Batch;objects:go.World;sample:int64;').Replace('return new Session { ','return new Session { debug:Debug.New(),objects:go.New(),sample:0, ')
    $end=$code.IndexOf("`n}",$code.IndexOf("pub fn frame("))+1
    if($end -le 0){throw "Missing gameplay frame adapter"}
    $extra=@'
    var qaAngle=0.0;
    if(ticks>0){qaAngle=100.0;}
    session.SetPose(1,-10.0,0.0,0.0,qaAngle);
    session.SetPose(2,500.0,0.0,0.0,qaAngle);
    Debug.Group(session.debug,"preview");
    Debug.DrawLabel(session.debug,0.0,2.0,0.0,"Play 预览",0xffd457,0);
    Debug.LogWarning(session.debug,"HUD QA",0);
    Debug.DrawWireBox(session.debug,0.0,0.0,0.0,2.6,2.6,2.6,0x73e6b4,0);
    const aim=skill.New();
    Assert(aim.Configure("cone",2.0,1.0,0.0,1.0,75.0));
    Assert(aim.Aim(0.0,-1.0,1.0,-1.0));aim.Draw(session.debug,-0.5,0x44cdff);
    SpawnProbe(session,ticks);
'@
    $code=$code.Insert($end,$extra+"`n")
    $code+=[Environment]::NewLine+[IO.File]::ReadAllText("$PSScriptRoot/RuntimeFixture.wang.in")
    $callbacks=@'
pub fn OnDrawGizmos(g:Gizmos.Context){
    if(g.id=="7"){
        Gizmos.DrawCircle(g.batch,g.x,g.y,g.z,1.5,0x44ddff,0);
        g.LocalLine(0.0,0.0,0.0,0.0,2.0,0.0,0x44ddff);
        Gizmos.DrawLabel(g.batch,g.x,g.y+2.0,g.z,"Scene "+ToString(g.frame),0xffffff,0);
    }
}
pub fn OnDrawGizmosSelected(g:Gizmos.Context){
    Assert(g.selected);
    Gizmos.DrawWireBox(g.batch,g.x,g.y,g.z,1.3,1.3,1.3,0xffad37,0);
}
'@
    if($InlineGizmos){
        $code+=[Environment]::NewLine+$callbacks.Replace('Gizmos.','Debug.')
    }else{
        [void][IO.Directory]::CreateDirectory("$project/Editor")
        [IO.File]::WriteAllText("$project/Editor/Gizmos.wang",'import "core/Gizmos.wang" as Gizmos;'+[Environment]::NewLine+'@Version("1")'+[Environment]::NewLine+$callbacks)
    }
    [IO.File]::WriteAllText("$project/src/gameplay.wang",$code)
    $scene | ConvertTo-Json -Depth 10 | Set-Content "$project/assets/main.scene"
    Push-Location "$engine/editor"
    try {
        $entry='tests/QuickKeysProbe.wang'
        Invoke-BeProcess $wang @('check',$entry,'--ownership') 180 -SlotWaitSeconds 30
        $build=Invoke-BeBuildBin -Wang $wang -Entry $entry -Root "$engine/editor" -LockedEditor -RequireOwnership -OutDir "$($run.FullName)/bin" -TimeoutSeconds 420 -SlotWaitSeconds 30 -ExtraArgs @('--backend','native','--no-plugins')
    } finally {Pop-Location}
    Copy-BeSourceEditorFonts $gui $build.Exe.DirectoryName
    Push-Location $project
    try {Invoke-BeProcess $build.Exe.FullName @($project,$engine) 90 -SlotWaitSeconds 30 -EditorShell}
    finally {Pop-Location}
    $disk=& "$engine/tools/read-scene.ps1" "$project/assets/main.scene"
    if(($disk.nodes[2].ui -join '+') -cne 'RectTransform+Image+Button'){throw 'Missing button components'}
    $output=[IO.Directory]::CreateDirectory("$engine/build/shots/quick-keys-$([guid]::NewGuid().ToString('N'))").FullName
    $texture=Get-Item "$project/assets/brick_256_4_17_402635_FFAE7D.png"
    Copy-Item -LiteralPath $texture.FullName -Destination $output
    foreach($name in 'button','shortcuts','play','play-ui','step','spawn','spawn-ui','component','texture','indicator','calendar','skill-only','gizmo','scene-selected','scene-unselected'){
        if(!(Convert-BeBmpToPng "$project/$name.bmp" "$output/$name.png")){throw "Failed to convert $name"}
    }
    $output
} finally {
    $env:LOCALAPPDATA=$previous
    Close-BeRunCache $run
}
