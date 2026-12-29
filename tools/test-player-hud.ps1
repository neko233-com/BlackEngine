#requires -Version 7.7
# One source, two native macOS builds. Check both the WBC and Metal readback.
$ErrorActionPreference='Stop'
if(!$IsMacOS){throw 'The Metal Player readback requires a macOS host'}
$root=Split-Path $PSScriptRoot
. "$root/scripts/guard.ps1"
. "$root/scripts/bmp.ps1"
$lease=New-BeRunCache
try {
    $work=$lease.FullName
    $shots=[IO.Directory]::CreateDirectory("$root/build/shots/player-hud-$([guid]::NewGuid().ToString('N'))").FullName
    $project="$work/Player"
    & "$root/tools/templates.ps1" -Action Create -Id demo3d -Project $project -ScenePreset gameplay | Out-Null
    $scene="$project/assets/main.scene"
    $doc=Get-Content $scene -Raw | ConvertFrom-Json -AsHashtable
    $doc.nodes+=@{id=990;name='Static';mesh='empty';ui=@('RectTransform','Toggle');position=@(-600,390,0);scale=@(1,1,1)}
    [IO.File]::WriteAllText($scene,($doc|ConvertTo-Json -Depth 32))
    $game="$project/src/gameplay.wang"
    $code=@'
import "GameObject.wang" as go;
import "core/Gizmos.wang" as Debug;
import "game/SkillIndicator.wang" as skill;
'@ + [Environment]::NewLine + [IO.File]::ReadAllText($game)
    $code=$code.Replace('pub class Session {','pub class Session { debug:Debug.Batch;objects:go.World;').Replace('return new Session { ','return new Session { debug:Debug.New(),objects:go.New(),')
    $end=$code.IndexOf("`n}",$code.IndexOf("pub fn frame("))+1
    $extra=@'
    if(session.objects.items.Len()==0){
        const widget=session.objects.Spawn("Clock","DateTimePicker",0);
        session.objects.Get(widget).Position(0.0,390.0,0.0);
        session.objects.Get(widget).SetValue(202402281530);
    }
    // UTF-8 偏移和嵌套参数
    Debug.Group(session.debug,"QA_DEV_ONLY");
    Debug.DrawWireBox(session.debug,0.0,0.0,0.0,4.0,3.0,4.0,0xff01fe,0);
    Debug.Check(session.debug,false,"QA_DEV_ONLY",0);
    Debug.DrawAxes(session.debug,0.0,1.0,0.0,2.0,0);
    Debug.DrawLabel(session.debug,0.0,2.0,0.0,"QA_DEV_ONLY"+ToString(1),0xfad451,0);
    Debug.DrawWireSphere(session.debug,2.0,1.0,0.0,0.9,0xff01fe,0);
    const target=skill.New();
    target.Configure("ring",3.0,2.2,1.6,1.0,90.0);
    target.Aim(0.0,0.0,0.0,0.0);target.Draw(session.debug,0.05,0x12f7ce);
'@
    $code=$code.Insert($end,$extra+"`n")
    $code+=[Environment]::NewLine+@'
// 发布时剔除完整的编辑器回调，包括非绘制语句。
pub fn OnDrawGizmos(g:Debug.Context){
    if(g.selected){Io.Println("BE_SCENE_ONLY_MARKER");}
}
pub fn OnDrawGizmosSelected(g:Debug.Context){
    g.LocalLine(0.0,0.0,0.0,1.0,0.0,0.0,0xffffff);
}
'@
    [IO.File]::WriteAllText($game,$code)
    foreach($name in 'release','development'){
        $dev=$name -ceq 'development'
        $out="$work/$name"
        & "$root/tools/player.ps1" macos -Project $project -OutDir $out -Width 1920 -Height 1080 -Development:$dev | Out-Null
        $app="$out/BlackEngine.app/Contents"
        $lib="$app/Resources/gameplay.wanglib"
        $raw=[Text.Encoding]::Latin1.GetString([IO.File]::ReadAllBytes($lib))
        if($raw.Contains('OnDrawGizmos') -or $raw.Contains('BE_SCENE_ONLY_MARKER')){throw "Scene callbacks leaked into $name"}
        foreach($token in 'QA_DEV_ONLY','DrawWireBox','DrawLabel','LogWarning'){
            if($raw.Contains($token) -ne $dev){throw "$name WBC profile mismatch for $token"}
        }
        if(!$raw.Contains('project_hud') -or !$raw.Contains('SkillIndicator')){throw "Missing $name gameplay HUD"}
        $bmp="$work/$name.bmp"
        Invoke-BeProcess "$app/MacOS/BlackEngine" @('--headless',"$app/Frameworks/libwang_embed.dylib",$lib,"$app/Resources/default.bemesh",$bmp) 60 -SlotWaitSeconds 30
        Convert-BeBmpToPng $bmp "$shots/$name.png"
        $image=Read-BeBmpInfo $bmp
        $pixels=[Text.Encoding]::Latin1.GetString($image.Bytes)
        if($image.Width -ne 1920 -or $image.Height -ne 1080 -or
            (Get-BeBmpPixel $image 705 140) -ne 0x293446 -or (Get-BeBmpPixel $image 403 150) -ne 0x42506a -or
            !$pixels.Contains([string][char]206+[char]247+[char]18) -or
            $pixels.Contains([string][char]254+[char]1+[char]255) -ne $dev){throw "Unexpected $name pixels in $shots"}
        if([IO.File]::ReadAllText($game) -cne $code -or (Test-Path "$project/src/core/Debug.wang")){throw 'Project modified by packaging'}
    }
    "PASS $shots"
} finally { Close-BeRunCache $lease }
