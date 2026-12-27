#requires -Version 7.7
# Materialize a new, reviewable be.scene/1 without touching the project entry.
param([Parameter(Mandatory)][string]$Project,[string]$Clip,
      [Parameter(Mandatory)][ValidatePattern('^[a-z][a-z0-9_-]{0,63}$')][string]$Name,
      [Parameter(Mandatory)][string]$Id,[Parameter(Mandatory)][string]$OutFile)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/../scripts/guard.ps1"
$suffix=if($Clip){'glb'}else{'scene'}
if($OutFile -cnotmatch ('^assets/[\p{L}\p{N}_-][\p{L}\p{N}_. -]{0,180}\.'+$suffix+'$')){throw "Output must be a new assets/NAME.$suffix"}
$projectDir=(Get-Item -LiteralPath $Project -Force).FullName
$root=Join-Path $projectDir assets
$lib="$root/libraries/$Name"
foreach($path in $projectDir,$root,"$root/libraries",$lib,"$lib/objects","$lib/art.tsv"){
    if((Get-Item -LiteralPath $path -Force).LinkType){throw 'Linked art path'}
}
$target=Join-Path $projectDir $OutFile
if([IO.Path]::Exists($target) -or [IO.Path]::Exists("$target.meta")){throw 'Scene destination already exists'}
$index=[IO.File]::ReadAllLines("$lib/art.tsv")
if(!$index.Count -or !$index[0].StartsWith("WAL1`t$Name`tart`t",[StringComparison]::Ordinal)){throw 'Expected an art group'}
$map=@{};$verified=@{}
for($i=1;$i -lt $index.Length;$i++){
    $pair=$index[$i].Split("`t")
    if($pair.Count -ne 2 -or $pair[0] -cnotmatch '^[a-z][a-z0-9_-]{0,63}$' -or $pair[1] -cnotmatch '^[0-9a-f]{64}\.[a-z0-9]{3,5}$'){throw 'Invalid art index'}
    $map.Add($pair[0],$pair[1])
}
function Get-ArtResource([string]$Key){
    if(!$map.ContainsKey($Key)){throw "Unknown art ID $Key"}
    if($verified.ContainsKey($Key)){return $verified[$Key]}
    $leaf=$map[$Key];$bucket=$leaf.Substring(0,2)
    $file="libraries/$Name/objects/$bucket/$leaf"
    $item=Get-Item -LiteralPath "$root/$file" -Force
    if($item.LinkType -or $item.Length -gt 64MB -or (Get-Item -LiteralPath $item.DirectoryName).LinkType){throw 'Invalid art object'}
    $body=[IO.File]::ReadAllBytes($item.FullName)
    if([Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($body)) -cne $leaf.Substring(0,64)){throw 'Art object changed'}
    $result=@{file=$file}
    if($leaf.EndsWith('.asset')){
        $result.doc=[Text.Encoding]::UTF8.GetString($body) | ConvertFrom-Json -AsHashtable -Depth 40 -DateKind String
        if($result.doc.format -cne 'be.art/1'){throw 'Unknown art document'}
    }
    if($Clip -and $leaf.EndsWith('.glb')){$result.data=$body}
    $verified[$Key]=$result
    return $result
}
function Get-LocalTrs($Node,$Engine,$Out){
    $p=$Node.position;$s=$Node.scale;$r=$Node.rotation
    $deg=[math]::PI/180
    $q=[Numerics.Quaternion]::Identity
    if($Engine -eq 'unreal'){
        $Out.position=@(($p[1]*0.01),($p[2]*0.01),(-$p[0]*0.01))
        $Out.scale=@($s[1],$s[2],$s[0])
        $q=[Numerics.Quaternion]::CreateFromYawPitchRoll((-$r[1]*$deg),($r[0]*$deg),(-$r[2]*$deg))
    }else{
        $Out.position=@($p[0],$p[1],$(if($p.Count -eq 3){$p[2]}else{0}))
        $Out.scale=@($s[0],$s[1],$(if($s.Count -eq 3){$s[2]}else{1}))
        if($Engine -eq 'unity'){
            $Out.position[2]=-$Out.position[2]
            if($r.Count -eq 4){$q=[Numerics.Quaternion]::new(-$r[0],-$r[1],$r[2],$r[3])}
        }elseif($Node['transform'] -and $Node.transform.Count -eq 12){
            $v=$Node.transform
            $mat=[Numerics.Matrix4x4]::new($v[0],$v[3],$v[6],0,$v[1],$v[4],$v[7],0,$v[2],$v[5],$v[8],0,0,0,0,1)
            $scale=[Numerics.Vector3]::One;$trans=[Numerics.Vector3]::Zero
            if(![Numerics.Matrix4x4]::Decompose($mat,[ref]$scale,[ref]$q,[ref]$trans)){throw 'Sheared Godot basis cannot be represented by a BE transform'}
            $Out.scale=@($scale.X,$scale.Y,$scale.Z)
        }elseif($Node['quaternion']){
            $v=$Node.quaternion;$q=[Numerics.Quaternion]::new($v[0],$v[1],$v[2],$v[3])
        }elseif($r -is [array]){
            $factor=1.0
            if($Node['rotation_degrees']){$r=$Node.rotation_degrees;$factor=$deg}
            $q=[Numerics.Quaternion]::CreateFromYawPitchRoll(($r[1]*$factor),($r[0]*$factor),($r[2]*$factor))
        }else{$q=[Numerics.Quaternion]::CreateFromYawPitchRoll(0,0,$r)}
    }
    if($q.LengthSquared() -lt 0.000001){throw 'Zero quaternion'}
    $m=[Numerics.Matrix4x4]::CreateFromQuaternion([Numerics.Quaternion]::Normalize($q))
    $Out.yaw=[math]::Asin([math]::Clamp([double](-$m.M13),-1.0,1.0))
    if([math]::Abs($m.M13) -gt 0.999999){$Out.pitch=0;$Out.roll=[math]::Atan2(-$m.M21,$m.M22)}
    else{$Out.pitch=[math]::Atan2($m.M23,$m.M33);$Out.roll=[math]::Atan2($m.M12,$m.M11)}
}
$nodes=[Collections.Generic.List[object]]::new()
$warnings=[Collections.Generic.HashSet[string]]::new()
$visited=[Collections.Generic.HashSet[string]]::new()
function Add-ArtScene([string]$Key,[string]$Scope,$Parent,[int]$Depth){
    if($Depth -gt 30 -or !$visited.Add($Key)){throw "Nested scene cycle or depth limit: $Key"}
    $resource=Get-ArtResource $Key
    if(!$resource['doc'] -or $resource.doc.kind -cne 'scene'){throw 'Choose a scene or prefab ID'}
    $doc=$resource.doc;$links=@{};$children=@{};$ids=@{}
    foreach($dep in $doc.dependencies){$links[$dep.ref]=$dep.id}
    foreach($n in $doc.nodes){
        $parentKey=[string]$n.parent
        if(!$children.ContainsKey($parentKey)){$children[$parentKey]=[Collections.Generic.List[object]]::new()}
        $children[$parentKey].Add($n)
        if(!$n.id -or $ids.ContainsKey($n.id)){throw 'Invalid scene identity'}
        $ids[$n.id]=[Convert]::ToInt64((Get-BeSha256Text "$Scope/$($n.id)").Substring(0,12),16)
    }
    $stack=[Collections.Generic.Stack[object]]::new()
    if(!$children.ContainsKey('')){throw 'Scene has no root'}
    for($i=$children[''].Count-1;$i -ge 0;$i--){$stack.Push($children[''][$i])}
    $count=0
    while($stack.Count){
        $n=$stack.Pop();$count++
        if($nodes.Count -ge 16384){throw 'Scene node limit'}
        $entity=[ordered]@{id=$ids[$n.id];name=$n.name;mesh='empty';active=(!$n.Contains("active") -or [bool]$n.active)}
        if($n.Contains('visible')){$entity.active=$entity.active -and $n.visible}
        if($n.parent){$entity.parent=$ids[$n.parent]}elseif($null -ne $Parent){$entity.parent=$Parent}
        Get-LocalTrs $n $doc.engine $entity
        $ref=[string]$n['mesh'];$material=$n['material_override']
        if($n['materials']){$material=$n.materials[0]}
        if($ref.StartsWith('#')){
            $res=$doc.resources[$ref.Substring(1)]
            if(!$res){throw "Missing Godot resource $ref"}
            if(!$material){$material=$res['material']}
            if($res.type -in 'BoxMesh','CubeMesh'){$entity.mesh='cube'}
            elseif($res.type -in 'PlaneMesh','QuadMesh'){$entity.mesh='plane'}
            if($res['size'] -and $res.size.Count -eq 3){for($k=0;$k -lt 3;$k++){$entity.scale[$k]*=$res.size[$k]}}
        }elseif($ref -in 'cube','/Engine/BasicShapes/Cube.Cube'){$entity.mesh='cube'}
        elseif($ref -in 'plane','/Engine/BasicShapes/Plane.Plane'){$entity.mesh='plane'}
        elseif($ref -and $links[$ref]){
            $file=(Get-ArtResource $links[$ref]).file
            if($file.EndsWith('.glb')){$entity.mesh=$file}
        }
        if($ref -and $entity.mesh -eq 'empty'){[void]$warnings.Add("Missing renderable mesh $ref")}
        if($entity.mesh -ne 'empty'){
            $entity.rgb='FFFFFF'
            $params=$null
            if($material -and $links[$material]){$params=(Get-ArtResource $links[$material]).doc.parameters}
            elseif($material -and $material.StartsWith('#')){$params=$doc.resources[$material.Substring(1)]}
            if($params){
                foreach($field in '_BaseColor','_Color','albedo_color','BaseColor'){
                    if($params[$field] -is [array]){
                        $entity.rgb=(@(foreach($v in $params[$field][0..2]){([int][math]::Round([math]::Clamp([double]$v,0.0,1.0)*255)).ToString('X2')}) -join '')
                        break
                    }
                }
            }
        }
        $nodes.Add($entity)
        if($n['instance']){
            $key2=$links[$n.instance]
            if(!$key2){throw "Unresolved nested scene: $($n.instance)"}
            $instance=Get-ArtResource $key2
            if($instance.file.EndsWith('.glb')){$entity.mesh=$instance.file;$entity.rgb='FFFFFF'}
            else{Add-ArtScene $key2 "$Scope/$($n.id)/$key2" $entity.id ($Depth+1)}
        }
        if($children.ContainsKey($n.id)){
            for($i=$children[$n.id].Count-1;$i -ge 0;$i--){$stack.Push($children[$n.id][$i])}
        }
    }
    if($count -ne $doc.nodes.Count){throw 'Unreachable scene nodes'}
    [void]$visited.Remove($Key)
}
if($Clip){
    . "$PSScriptRoot/art-skin.ps1"
    $skin=Get-ArtResource $Id
    $anim=Get-ArtResource $Clip
    $binding=Add-ArtAnimation $skin.data $anim.doc
    $temp=Join-Path $root ('be-clip-'+[guid]::NewGuid().ToString('N')+'.glb~')
    try{
        [IO.File]::WriteAllBytes($temp,$binding.bytes)
        [IO.File]::Move($temp,$target,$false)
    }finally{[IO.File]::Delete($temp)}
    [ordered]@{ok=$true;path=$OutFile;tracks=$binding.matched;unmatched=$binding.unmatched;bytes=$binding.bytes.Length}|ConvertTo-Json -Compress
    return
}
Add-ArtScene $Id $Id $null 0
$scene=[ordered]@{format='be.scene/1';camera=[ordered]@{eye=@(4,4,6);target=@(0,0,0);fov=50};sun=[ordered]@{direction=@(-0.4,-1,-0.6);intensity=1;ambient=0.25};nodes=$nodes}
$tmp=Join-Path $root ('be-art-'+[guid]::NewGuid().ToString('N')+'.scene~')
try{
    [IO.File]::WriteAllText($tmp,($scene|ConvertTo-Json -Depth 12 -Compress))
    $null=& "$PSScriptRoot/read-scene.ps1" -Scene $tmp
    [IO.File]::Move($tmp,$target,$false)
}finally{[IO.File]::Delete($tmp)}
[ordered]@{ok=$true;path=$OutFile;nodes=$nodes.Count;warnings=@($warnings)}|ConvertTo-Json -Compress
