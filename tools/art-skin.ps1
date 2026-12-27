#requires -Version 7.7
# One editable UE4 skeletal LOD, one section. No platform render buffers.
function Get-SkinLayout($Pkg,[int]$BoneCount){
    $b=$Pkg.data;$e=$Pkg.main
    $at=$e.afterBones
    if($at+4 -gt $e.end -or [BitConverter]::ToInt32($b,$at) -ne $BoneCount){throw 'Invalid skeleton name map'}
    $at+=4+12*$BoneCount
    if($at+48 -gt $e.end -or [BitConverter]::ToInt32($b,$at) -lt 1 -or [BitConverter]::ToInt32($b,$at+6) -ne 1){throw 'Requires one skeletal mesh section'}
    $rigid=0;$rigidAt=0
    if($Pkg.ue4 -lt 500){
        $indices=$at+41
        $length=[BitConverter]::ToInt32($b,$at+37)
        if($length -lt 3 -or $length -gt 1500000 -or $length -ne 3*[BitConverter]::ToInt32($b,$at+20) -or $indices+2*$length+18 -gt $e.end){throw 'Invalid skeletal index buffer'}
        $active=$indices+2*$length;$n=[BitConverter]::ToInt32($b,$active)
        if($n -lt 1 -or $n -gt $BoneCount){throw 'Invalid active bones'}
        $section=$active+4+2*$n
        if([BitConverter]::ToInt32($b,$section) -ne 1){throw 'Unsupported skeletal chunks'}
        $rigid=[BitConverter]::ToInt32($b,$section+10);$rigidAt=$section+14
        if($rigid -lt 0 -or $rigid -gt 65535){throw 'Invalid rigid vertex count'}
        $softAt=$rigidAt+61*$rigid+4
    }else{$softAt=$at+46}
    if($softAt -gt $e.end){throw 'Truncated skeletal section'}
    $soft=[BitConverter]::ToInt32($b,$softAt-4)
    if($soft -lt 0 -or $soft+$rigid -lt 3 -or $soft+$rigid -gt 65535){throw 'Invalid soft vertex count'}
    $palette=$softAt+76*$soft
    if($palette+4 -gt $e.end){throw 'Truncated skeletal vertices'}
    $n=[BitConverter]::ToInt32($b,$palette)
    if($n -lt 1 -or $n -gt $BoneCount -or $palette+2*$n+12 -gt $e.end){throw 'Invalid skeletal palette'}
    $bones=[int[]]::new($n)
    for($i=0;$i -lt $n;$i++){
        $bones[$i]=[BitConverter]::ToUInt16($b,$palette+4+2*$i)
        if($bones[$i] -ge $BoneCount){throw 'Invalid bone map'}
    }
    $end=$palette+4+2*$n
    if($Pkg.ue4 -ge 500){
        $indices=$end+51
        if($indices -gt $e.end -or [BitConverter]::ToInt32($b,$end) -ne $soft -or $b[$end+42] -ne 2){throw 'Unsupported skeletal section layout'}
        $length=[BitConverter]::ToInt32($b,$end+47)
        if($length -lt 3 -or $length -gt 1500000 -or $length -ne 3*[BitConverter]::ToInt32($b,$at+18) -or $indices+2*$length -gt $e.end){throw 'Invalid skeletal triangles'}
    }elseif([BitConverter]::ToInt32($b,$end) -ne $rigid -or [BitConverter]::ToInt32($b,$end+4) -ne $soft){throw 'Unexpected skeletal vertex layout'}
    @{palette=$bones;vertices=($soft+$rigid);softAt=$softAt;rigidAt=$rigidAt;rigid=$rigid;indices=$indices;count=$length}
}
function Write-ArtGlb($Doc,[byte[]]$Buffer){
    $Doc.buffers[0].byteLength=$Buffer.Length
    $json=[Text.Encoding]::UTF8.GetBytes(($Doc|ConvertTo-Json -Depth 24 -Compress))
    $padded=($json.Length+3) -band -4
    $glb=[byte[]]::new(28+$padded+$Buffer.Length)
    $writer=[IO.BinaryWriter]::new([IO.MemoryStream]::new($glb))
    try{
        $writer.Write(0x46546c67);$writer.Write(2);$writer.Write($glb.Length)
        $writer.Write([int]$padded);$writer.Write(0x4e4f534a);$writer.Write($json)
        while($writer.BaseStream.Position%4){$writer.Write([byte]32)}
        $writer.Write($Buffer.Length);$writer.Write(0x004e4942);$writer.Write($Buffer)
    }finally{$writer.Dispose()}
    return ,$glb
}
function Convert-UeSkin($Pkg,$Bones){
    $layout=Get-SkinLayout $Pkg $Bones.Count
    $raw=$Pkg.data;$n=$layout.vertices;$stride=44
    $startIndex=$n*$stride;$startMatrices=($startIndex+2*$layout.count+3) -band -4
    $bin=[byte[]]::new($startMatrices+64*$Bones.Count)
    $min=@(1e30,1e30,1e30);$max=@(-1e30,-1e30,-1e30)
    for($i=0;$i -lt $n;$i++){
        $at=if($i -lt $layout.rigid){$layout.rigidAt+$i*61}else{$layout.softAt+76*($i-$layout.rigid)}
        $out=$i*$stride
        $nx=$raw[$at+20]-127.5;$ny=$raw[$at+21]-127.5;$nz=$raw[$at+22]-127.5
        $norm=[math]::Sqrt($nx*$nx+$ny*$ny+$nz*$nz)
        if($norm -lt 1){throw 'Missing skinned normal'}
        for($k=0;$k -lt 3;$k++){
            $axis=($k+1)%3;$sign=if($k -eq 2){-1}else{1}
            $v=[single]($sign*[BitConverter]::ToSingle($raw,$at+$axis*4)*0.01)
            if(![single]::IsFinite($v)){throw 'Invalid skinned vertex'}
            if($v -lt $min[$k]){$min[$k]=$v}
            if($v -gt $max[$k]){$max[$k]=$v}
            [BitConverter]::GetBytes($v).CopyTo($bin,$out+4*$k)
            $normal=[single](($raw[$at+20+$axis]-127.5)*$sign/$norm)
            [BitConverter]::GetBytes($normal).CopyTo($bin,$out+12+4*$k)
        }
        [Array]::Copy($raw,$at+24,$bin,$out+24,8)
        $sum=0
        for($k=0;$k -lt 8;$k++){
            if($i -lt $layout.rigid -and $k){break}
            $weight=if($i -lt $layout.rigid){255}else{$raw[$at+68+$k]}
            if(!$weight){continue}
            $joint=$raw[$at+60+$k]
            if($joint -ge $layout.palette.Length -or $k -gt 3){throw 'Requires at most four skin influences per vertex'}
            [BitConverter]::GetBytes([uint16]$layout.palette[$joint]).CopyTo($bin,$out+32+2*$k)
            $bin[$out+40+$k]=$weight;$sum+=$weight
        }
        if($sum -ne 255){throw 'Invalid skin weight sum'}
    }
    for($i=0;$i -lt $layout.count;$i++){
        if([BitConverter]::ToUInt16($raw,$layout.indices+2*$i) -ge $n){throw 'Out-of-range skinned triangle'}
    }
    [Array]::Copy($raw,$layout.indices,$bin,$startIndex,2*$layout.count)
    $nodes=[Collections.Generic.List[object]]::new();$world=[Collections.Generic.List[Numerics.Matrix4x4]]::new()
    $roots=@($Bones.Count)
    for($i=0;$i -lt $Bones.Count;$i++){
        $b=$Bones[$i];$p=$b.position;$s=$b.scale;$r=$b.rotation
        $q=[Numerics.Quaternion]::new(-$r[1],-$r[2],$r[0],$r[3])
        if($q.LengthSquared() -lt 0.001){throw 'Invalid bone quaternion'}
        $q=[Numerics.Quaternion]::Normalize($q)
        $mat=[Numerics.Matrix4x4]::CreateScale($s[1],$s[2],$s[0]) * [Numerics.Matrix4x4]::CreateFromQuaternion($q) *
            [Numerics.Matrix4x4]::CreateTranslation(($p[1]*0.01),($p[2]*0.01),(-$p[0]*0.01))
        $node=[ordered]@{name=$b.name;translation=@(($p[1]*0.01),($p[2]*0.01),(-$p[0]*0.01));rotation=@($q.X,$q.Y,$q.Z,$q.W);scale=@($s[1],$s[2],$s[0])}
        if($b.parent -ge 0){
            $mat=$mat*$world[$b.parent];$parent=$nodes[$b.parent]
            if(!$parent['children']){$parent.children=@()}
            $parent.children+=$i
        }else{$roots+=$i}
        $world.Add($mat);$nodes.Add($node)
        $inverse=[Numerics.Matrix4x4]::Identity
        if(![Numerics.Matrix4x4]::Invert($mat,[ref]$inverse)){throw 'Singular rest pose'}
        # Inverting an affine TRS with the SIMD implementation can round
        # the last homogeneous coordinate away from its exact value.
        $inverse.M14=0;$inverse.M24=0;$inverse.M34=0;$inverse.M44=1
        for($k=0;$k -lt 16;$k++){
            $field='M'+(1+[int][math]::Floor($k/4))+(1+$k%4)
            [BitConverter]::GetBytes([single]$inverse.$field).CopyTo($bin,$startMatrices+64*$i+4*$k)
        }
    }
    $nodes.Add([ordered]@{mesh=0;skin=0;name=$Pkg.main.name})
    $doc=[ordered]@{asset=[ordered]@{version='2.0';generator='BlackEngine'};scene=0;scenes=@([ordered]@{nodes=$roots});nodes=$nodes
        skins=@([ordered]@{joints=@(0..($Bones.Count-1));inverseBindMatrices=6})
        meshes=@([ordered]@{name=$Pkg.main.name;primitives=@([ordered]@{attributes=[ordered]@{POSITION=0;NORMAL=1;TEXCOORD_0=2;JOINTS_0=3;WEIGHTS_0=4};indices=5;mode=4})})
        buffers=@([ordered]@{byteLength=$bin.Length})
        bufferViews=@([ordered]@{buffer=0;byteLength=$startIndex;byteStride=$stride;target=34962},
            [ordered]@{buffer=0;byteOffset=$startIndex;byteLength=2*$layout.count;target=34963},
            [ordered]@{buffer=0;byteOffset=$startMatrices;byteLength=64*$Bones.Count})
        accessors=@([ordered]@{bufferView=0;componentType=5126;count=$n;type='VEC3';min=$min;max=$max},
            [ordered]@{bufferView=0;componentType=5126;byteOffset=12;count=$n;type='VEC3'},
            [ordered]@{bufferView=0;componentType=5126;byteOffset=24;count=$n;type='VEC2'},
            [ordered]@{bufferView=0;componentType=5123;byteOffset=32;count=$n;type='VEC4'},
            [ordered]@{bufferView=0;componentType=5121;normalized=$true;byteOffset=40;count=$n;type='VEC4'},
            [ordered]@{bufferView=1;componentType=5123;count=$layout.count;type='SCALAR'},
            [ordered]@{bufferView=2;componentType=5126;count=$Bones.Count;type='MAT4'})}
    Write-ArtGlb $doc $bin
}
function Add-ArtAnimation([byte[]]$Glb,$Clip){
    if($Clip.kind -cne 'animation' -or $Clip.engine -cne 'unreal' -or $Clip.seconds -le 0 -or
       $Glb.Length -lt 32 -or [BitConverter]::ToUInt32($Glb,0) -ne 0x46546c67){throw 'Expected a UE clip and a skinned GLB'}
    $jsonLength=[BitConverter]::ToInt32($Glb,12)
    if($jsonLength -lt 2 -or $jsonLength -gt $Glb.Length-28){throw 'Invalid GLB JSON length'}
    $doc=[Text.Encoding]::UTF8.GetString($Glb,20,$jsonLength)|ConvertFrom-Json -AsHashtable -DateKind String -Depth 32
    if($doc.asset.generator -cne 'BlackEngine' -or !$doc['skins'] -or $doc.skins.Count -ne 1){throw 'Expected a converted Unreal skeletal mesh'}
    $bones=@{}
    foreach($index in $doc.skins[0].joints){$bones.Add($doc.nodes[$index].name,$index)}
    $anim=[ordered]@{name=$Clip.name;channels=[Collections.Generic.List[object]]::new();samplers=[Collections.Generic.List[object]]::new()}
    $memory=[IO.MemoryStream]::new();$writer=[IO.BinaryWriter]::new($memory)
    try{
        $writer.Write($Glb,$jsonLength+28,$Glb.Length-28-$jsonLength)
        $times=@{};$matched=0;$missing=[Collections.Generic.List[string]]::new()
        foreach($track in $Clip.tracks){
            if(!$bones.ContainsKey($track.bone)){$missing.Add($track.bone);continue}
            $joint=$bones[$track.bone];$matched++
            foreach($field in 'PosKeys','RotKeys','ScaleKeys'){
                $keys=$track[$field]
                if(!$keys.Count){continue}
                $width=if($field -eq 'RotKeys'){4}else{3}
                $path=switch($field){'PosKeys'{'translation'} 'RotKeys'{'rotation'} 'ScaleKeys'{'scale'}}
                $count=[int]($keys.Count/$width)
                if($count*$width -ne $keys.Count -or $count -gt 1000000 -or $memory.Length+20*$count -gt 64MB){throw 'Invalid key buffer'}
                if(!$times.ContainsKey($count)){
                    $times[$count]=$doc.accessors.Count
                    $last=if($count -eq 1){0.0}else{[single]$Clip.seconds}
                    $doc.accessors+=@([ordered]@{bufferView=$doc.bufferViews.Count;type='SCALAR';componentType=5126;count=$count;min=@(0);max=@($last)})
                    $doc.bufferViews+=@([ordered]@{buffer=0;byteOffset=$memory.Position;byteLength=$count*4})
                    for($i=0;$i -lt $count;$i++){$writer.Write([single]($last*$i/[math]::Max(1,($count-1))))}
                }
                $anim.channels.Add([ordered]@{sampler=$anim.samplers.Count;target=[ordered]@{node=$joint;path=$path}})
                $anim.samplers.Add([ordered]@{input=$times[$count];output=$doc.accessors.Count;interpolation='LINEAR'})
                $doc.accessors+=@([ordered]@{bufferView=$doc.bufferViews.Count;type="VEC$width";componentType=5126;count=$count})
                $doc.bufferViews+=@([ordered]@{buffer=0;byteOffset=$memory.Position;byteLength=$keys.Count*4})
                for($i=0;$i -lt $keys.Count;$i+=$width){
                    $x=$keys[$i];$y=$keys[$i+1];$z=$keys[$i+2]
                    if($field -eq 'RotKeys'){
                        $q=[Numerics.Quaternion]::new(-$y,-$z,$x,$keys[$i+3])
                        if($q.LengthSquared() -lt 0.001){throw 'Invalid animation rotation'}
                        $q=[Numerics.Quaternion]::Normalize($q)
                        $writer.Write($q.X);$writer.Write($q.Y);$writer.Write($q.Z);$writer.Write($q.W)
                    }elseif($field -eq 'PosKeys'){
                        $writer.Write([single]($y*0.01));$writer.Write([single]($z*0.01));$writer.Write([single](-$x*0.01))
                    }else{$writer.Write([single]$y);$writer.Write([single]$z);$writer.Write([single]$x)}
                }
            }
        }
        if(!$matched -or !$anim.channels.Count){throw 'No matching animation bones'}
        $doc.animations=@($anim)
        return @{bytes=(Write-ArtGlb $doc $memory.ToArray());matched=$matched;unmatched=$missing.ToArray()}
    }finally{$writer.Dispose();$memory.Dispose()}
}
