#requires -Version 7.7
# Compile a portable, data-only view adapter into the same WBC generation as
# gameplay. No project code runs at build time and the 68-value ABI is intact.
param([Parameter(Mandatory)][string]$Entry,[Parameter(Mandatory)][string]$Gameplay,
      [Parameter(Mandatory)][string]$Scene,[string]$Platform,[switch]$Development,[switch]$Versioned)
$ErrorActionPreference='Stop'
$engine=Split-Path $PSScriptRoot
$code=[IO.File]::ReadAllText($Gameplay)
$objects=$code -cmatch '(?m)(?:^|(?<=;))\s*import\s+"GameObject\.wang"\s+as\s+(\w+)\s*;' -and
    $code -cmatch ('\bobjects\s*:\s*'+$Matches[1]+'\.World\s*;')
$drawing=$code -cmatch '(?m)(?:^|(?<=;))\s*import\s+"core/Debug\.wang"\s+as\s+(\w+)\s*;' -and
    $code -cmatch ('\bdebug\s*:\s*'+$Matches[1]+'\.Batch\s*;')
# A debug-only session needs no renderer in production.
if(!$Development -and ![IO.File]::Exists("$(Split-Path $Gameplay)/game/SkillIndicator.wang")){$drawing=$false}
if(!$objects -and !$drawing -and (!$Scene -or ![IO.File]::Exists($Scene) -or
    ![IO.File]::ReadAllText($Scene).Contains('"ui"'))){return}
$dir=Split-Path $Entry
$source=[IO.File]::ReadAllText($Entry)
$session='session';$type='gameplay.Session'
if($Platform -in 'macos','android','ios'){$session='session.game';$type='NativePlayerSession'}
$body=[Text.StringBuilder]::new()
function Real($n){[double]$v=$n;return $v.ToString('0.0###############',[Globalization.CultureInfo]::InvariantCulture)}
$doc=& "$PSScriptRoot/read-scene.ps1" -Scene $Scene
$cam=$doc.camera
$camera=(@($cam.eye)+@($cam.target)+@($cam.fov) | ForEach-Object {Real $_}) -join ','
$orbit='0.0'
if($Versioned){$orbit="$session.poses.Get(0)"}
if($drawing){
    $source=$source -creplace '(pub fn project_frame\([^)]*\)[^{]*\{)',('$1 '+$session+'.debug.BeginFrame(ticks); ')
    $guard=if($Development){'strokes.VisibleAt(i as int32)'}else{'edge.skill'}
    $messages=if($Development){'var messageY:int64=12;'}else{''}
    $screen=if($Development){
@'
            if(edge.screen){
                var top=edge.y as int64;
                if(top<0){top=messageY;messageY+=24;}
                hud.Text(edge.x as int64,top,Math.Imin(720,edge.label.Len()*15+8),0x131c2b,edge.rgb,edge.label);
                continue;
            }
'@
    }else{''}
    $label=if($Development){'edge.label'}else{'""'}
    [void]$body.AppendLine(@"
    const strokes=$session.debug;
    $messages
    for i in 0..strokes.count{
        const edge=strokes.lines.Get(i as int32);
        if($guard){
$screen
            hud.Line(edge.x,edge.y,edge.z,edge.u,edge.v,edge.w,edge.rgb,$label);
        }
    }
"@)
}
$ids=@{}
foreach($node in $doc.nodes){
    if(!$node.Contains('ui')){continue}
    $kind='RectTransform'
    foreach($k in 'VirtualList','Button','DateTimePicker','DatePicker','TimePicker','Slider','Toggle','ProgressBar','HealthBar','Text','RawImage','Image','RectMask2D','RectMask'){
        if($node.ui -ccontains $k){$kind=$k;break}
    }
    $parent=0L
    if($null -ne $node['parent'] -and $ids.ContainsKey([long]$node.parent)){$parent=$ids[[long]$node.parent]}
    $id=-1L-$ids.Count;$ids[[long]$node.id]=$id
    $x=Real $node.position[0];$y=Real $node.position[1]
    $sx=Real $node.scale[0];$sy=Real $node.scale[1]
    $visible=([string]$node.activeInHierarchy).ToLowerInvariant()
    if($Versioned -and $node['actor'] -and !$parent){
        $at=[int]$node.actor*4
        $x+="+$session.poses.Get($at)";$y+="+$session.poses.Get($($at+1))"
        $visible+=" && $session.poses.Get($($at+3))!=100.0"
    }
    $color=0xe2e8f0;$text=''
    if($kind -ceq 'Button'){$color=0x2362a9;$text='Button'}
    if($kind -ceq 'Text'){$color=0xffffff;$text='Text'}
    if($kind -ceq 'ProgressBar'){$color=0x419aff;$text='50'}
    if($kind -ceq 'HealthBar'){$color=0x36cf91;$text='100'}
    if($kind -ceq 'VirtualList'){$color=0x303744}
    [void]$body.AppendLine("    hud.Node($id,$parent,`"$kind`",$visible,$x,$y,$sx,$sy,0,0,$color,`"$text`");")
    if($node.ui -ccontains 'RectMask2D' -or $node.ui -ccontains 'RectMask'){
        [void]$body.AppendLine("    hud.Mask($id);")
    }
}
if($objects){
    [void]$body.AppendLine(@"
    const world=$session.objects;
    for i in 0..world.items.Len(){
        const n=world.items.Get(i as int32);
        if(n.kind!="empty" && n.kind!="cube" && n.kind!="plane" && n.kind!="pyramid"){
            hud.Node(n.handle,n.parent,n.kind,n.active,n.x,n.y,n.sx,n.sy,n.width,n.height,n.color,n.text);
        }
    }
    const output=hud.Finish();
    if(hud.changed>0 && world.Alive(hud.changed)){
        world.Get(hud.changed).SetValue(hud.value);
    }
    return output;
"@)
}else{[void]$body.AppendLine('    return hud.Finish();')}
foreach($name in 'runtime/PlayerHud.wang','ui/DateTimePicker.wang','ui/ProgressBar.wang'){
    $from="$engine/src/$name";$dest="$dir/$name"
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest))
    if(![IO.File]::Exists($dest)){[IO.File]::Copy($from,$dest)}
    elseif((Get-FileHash $dest).Hash -cne (Get-FileHash $from).Hash){throw "Unexpected HUD module: $dest"}
}
$source='import "runtime/PlayerHud.wang" as be_hud;'+[Environment]::NewLine+$source+@"

pub fn project_hud_open(now:int64)->be_hud.Hud{
    const hud=be_hud.New(now);
    hud.Camera($camera);
    return hud;
}
pub fn project_hud(session:$type,hud:be_hud.Hud,packet:int64)->string{
    hud.Begin(packet,$orbit);
$body
}
"@
[IO.File]::WriteAllText($Entry,$source)
