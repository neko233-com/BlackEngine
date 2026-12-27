#requires -Version 7.7
# Read versioned editor packages as data. Never follow a serialized filename.
function Read-UeString($Reader,[int]$Limit=32768) {
    $n=$Reader.ReadInt32()
    if(!$n){return ''}
    if($n -lt -$Limit -or $n -gt $Limit){throw 'Unreal string size'}
    $wide=$n -lt 0
    $bytes=if($wide){-2*$n}else{$n}
    if($bytes -gt $Reader.BaseStream.Length-$Reader.BaseStream.Position){throw 'Truncated Unreal string'}
    $body=$Reader.ReadBytes($bytes)
    if($body[-1] -or ($wide -and $body[-2])){throw 'Unterminated Unreal string'}
    if($wide){return [Text.UnicodeEncoding]::new($false,$false,$true).GetString($body,0,$bytes-2)}
    [Text.Encoding]::Latin1.GetString($body,0,$bytes-1)
}
function Read-UeName($Reader,$Names){
    $idx=$Reader.ReadInt32();$num=$Reader.ReadInt32()
    if($idx -lt 0 -or $idx -ge $Names.Count -or $num -lt 0){throw 'Invalid Unreal name index'}
    if($num){return "$($Names[$idx])_$($num-1)"}
    $Names[$idx]
}
function Read-UePackage([byte[]]$Data) {
    $s=[IO.MemoryStream]::new($Data,$false)
    $r=[IO.BinaryReader]::new($s)
    try {
        if($s.Length -lt 96 -or $r.ReadUInt32() -ne 2653586369L){throw 'invalid_unreal_package'}
        $legacy=$r.ReadInt32()
        if($legacy -lt -9 -or $legacy -gt -5){return}
        $null=$r.ReadInt32();$v=$r.ReadInt32();$u=0
        if($legacy -le -8){$u=$r.ReadInt32()}
        if($r.ReadInt32() -or $v -lt 434 -or $v -gt 522 -or $u -gt 1018 -or ($legacy -le -8 -and $u -lt 1000)){return}
        if($u -ge 1016){$s.Position+=20;$header=$r.ReadInt32()}
        $custom=$r.ReadInt32()
        if($custom -lt 0 -or $custom -gt 4096){throw 'Invalid Unreal versions'}
        if($legacy -eq -5 -and $custom){return}
        $s.Position+=20*$custom
        if($u -lt 1016){$header=$r.ReadInt32()}
        if($header -lt $s.Position -or $header -gt $Data.Length){throw 'Invalid Unreal header'}
        $null=Read-UeString $r
        if($r.ReadUInt32() -band 0x80002200L){return}
        $nc=$r.ReadInt32();$np=$r.ReadInt32()
        if($u -ge 1008){$s.Position+=8}
        if($v -ge 516){$null=Read-UeString $r}
        if($v -ge 459){$s.Position+=8}
        $ec=$r.ReadInt32();$ep=$r.ReadInt32();$ic=$r.ReadInt32();$ip=$r.ReadInt32()
        $is=28+8*[int]($v -ge 520)+4*[int]($u -ge 1003)
        $es=68+4*[int]($v -ge 485)+20*[int]($v -ge 507)+4*[int]($v -ge 508)+8*[int]($v -ge 511)+4*[int]($u -ge 1003)-16*[int]($u -ge 1005)+4*[int]($u -ge 1006)+16*[int]($u -ge 1010)
        if($nc -lt 1 -or $nc -gt 262144 -or $ic -lt 1 -or $ic -gt 131072 -or $ec -lt 1 -or $ec -gt 131072 -or
           $np -lt $s.Position -or $ip -lt $np -or $ep -lt $ip+$ic*$is -or $header -lt $ep+$ec*$es){throw 'Invalid Unreal tables'}
        $names=[string[]]::new($nc);$s.Position=$np
        for($i=0;$i -lt $nc;$i++){
            $names[$i]=Read-UeString $r
            if($v -ge 504){$s.Position+=4}
            if($s.Position -gt $ip -or !$names[$i]){throw 'Invalid Unreal name map'}
        }
        $objects=@{}
        for($i=0;$i -lt $ic;$i++){
            $s.Position=$ip+$i*$is
            $pkg=Read-UeName $r $names;$type=Read-UeName $r $names
            $outer=$r.ReadInt32();$label=Read-UeName $r $names
            $objects[(-1-$i)]=@{type=$type;name=$label;outer=$outer;package=$pkg;index=(-1-$i)}
        }
        $exports=[Collections.Generic.List[object]]::new()
        $primary=$null;$bulk=$header
        for($i=0;$i -lt $ec;$i++){
            $s.Position=$ep+$es*$i
            $class=$r.ReadInt32();$null=$r.ReadInt32()
            if($v -ge 508){$null=$r.ReadInt32()}
            $outer=$r.ReadInt32();$label=Read-UeName $r $names;$flags=$r.ReadUInt32()
            if($v -ge 511){$startSize=$r.ReadInt64();$start=$r.ReadInt64()}
            else{$startSize=$r.ReadInt32();$start=$r.ReadInt32()}
            if($start -lt $header -or $startSize -lt 0 -or $start -gt $s.Length-$startSize){throw 'Invalid Unreal export span'}
            $type=if($class -lt 0 -and $objects.ContainsKey($class)){$objects[$class].name}else{''}
            $obj=@{name=$label;type=$type;outer=$outer;start=[int]$start;end=[int]($start+$startSize);index=($i+1);class=$class}
            $objects[($i+1)]=$obj;$exports.Add($obj)
            if($obj.end -gt $bulk){$bulk=$obj.end}
            if(!$outer -and $type -in 'Material','MaterialInstanceConstant','StaticMesh','SkeletalMesh','Skeleton','AnimSequence','World'){
                if($primary){throw 'Multiple primary Unreal exports'}
                $primary=$obj
            }
        }
        if(!$primary){return}
        @{ue4=$v;ue5=$u;names=$names;objects=$objects;exports=$exports;main=$primary;bulk=$bulk;data=$Data}
    } finally {$r.Dispose()}
}

function Get-UeReference($Pkg,[int]$Index){
    $stack=[Collections.Generic.List[string]]::new()
    while($Index){
        if(!$Pkg.objects.ContainsKey($Index) -or $stack.Count -ge 32){throw 'Invalid Unreal outer chain'}
        $o=$Pkg.objects[$Index];$stack.Insert(0,$o.name);$Index=$o.outer
    }
    $stack -join '.'
}
function Read-UeValue($Pkg,$Reader,[int]$End,[string]$Type,[string]$Struct,[int]$Depth){
    $s=$Reader.BaseStream;$size=$End-$s.Position
    switch($Type){
        'FloatProperty' {if($size -eq 4){return $Reader.ReadSingle()}}
        'DoubleProperty' {if($size -eq 8){return $Reader.ReadDouble()}}
        'IntProperty' {if($size -eq 4){return $Reader.ReadInt32()}}
        'ObjectProperty' {if($size -eq 4){return $Reader.ReadInt32()}}
        'StrProperty' {return Read-UeString $Reader}
        {$_ -in 'NameProperty','ByteProperty','EnumProperty'} {
            if($size -eq 1){return $Reader.ReadByte()}
            if($size -eq 8){return Read-UeName $Reader $Pkg.names}
        }
        'StructProperty' {
            if($Struct -in 'Vector','Vector3f','Rotator','LinearColor','Quat','Quat4f','Vector2D','Vector2f'){
                $count=if($Struct -in 'LinearColor','Quat','Quat4f'){4}elseif($Struct -in 'Vector2D','Vector2f'){2}else{3}
                if($size -ne $count*4 -and $size -ne $count*8){throw 'Invalid Unreal vector'}
                $arr=[double[]]::new($count)
                for($k=0;$k -lt $count;$k++){
                    $x=if($size -eq $count*4){$Reader.ReadSingle()}else{$Reader.ReadDouble()}
                    if(![double]::IsFinite($x)){throw 'Invalid Unreal coordinate'}
                    $arr[$k]=$x
                }
                return ,$arr
            }
            if($Struct -eq 'FrameRate' -and $size -eq 8){return ,@($Reader.ReadInt32(),$Reader.ReadInt32())}
            if($Struct -match 'MaterialInput$|^ExpressionInput$' -and $size -ge 4){return $Reader.ReadInt32()}
            if($Struct -in 'MaterialParameterInfo','RawAnimSequenceTrack'){
                return Read-UeFields $Pkg $Reader $End ($Depth+1)
            }
        }
    }
}
function Read-UeFields($Pkg,$Reader,[int]$End,[int]$Depth=0){
    if($Depth -gt 8){throw 'Nested Unreal tags'}
    $s=$Reader.BaseStream;$fields=[ordered]@{}
    for($field=0;$field -lt 8192 -and $s.Position+8 -le $End;$field++){
        $key=Read-UeName $Reader $Pkg.names
        if($key -ceq 'None'){return $fields}
        $type=Read-UeName $Reader $Pkg.names
        $struct='';$element='';$bool=$false
        if($Pkg.ue5 -ge 1012){
            $remaining=$Reader.ReadInt32()
            for($i=0;$remaining -gt 0;$i++){
                if($i -gt 32){throw 'Invalid Unreal type tree'}
                $t=Read-UeName $Reader $Pkg.names
                if(!$i){$struct=$t;$element=$t}
                $remaining=$remaining-1+$Reader.ReadInt32()
            }
            $len=$Reader.ReadInt32();$flags=$Reader.ReadByte()
            if($flags -band 1){$s.Position+=4}
            if($flags -band 2){$s.Position+=16}
            if($flags -band 4){throw 'Extended property tags not supported'}
            $bool=[bool]($flags -band 16)
        }else{
            $len=$Reader.ReadInt32();$null=$Reader.ReadInt32()
            if($type -eq 'StructProperty'){$struct=Read-UeName $Reader $Pkg.names;if($Pkg.ue4 -ge 441){$s.Position+=16}}
            if($type -eq 'BoolProperty'){$bool=$Reader.ReadBoolean()}
            if($type -in 'ByteProperty','EnumProperty','ArrayProperty','SetProperty'){$element=Read-UeName $Reader $Pkg.names}
            if($type -eq 'MapProperty'){$s.Position+=16}
            if($Pkg.ue4 -ge 503 -and $Reader.ReadBoolean()){$s.Position+=16}
            if($Pkg.ue5 -eq 1011 -and $Reader.ReadByte()){throw 'Extended property tags not supported'}
        }
        $stop=$s.Position+$len
        if($len -lt 0 -or $stop -gt $End){throw "Invalid Unreal tag length $key"}
        $value=$null
        if($type -eq 'BoolProperty'){$value=$bool}
        elseif($type -eq 'ArrayProperty' -and $len -ge 4){
            $count=$Reader.ReadInt32()
            if($count -lt 0 -or $count -gt 16777216){throw 'Invalid Unreal array'}
            if($element -in 'NameProperty','ObjectProperty' -and $count -le 65536){
                $items=[Collections.Generic.List[object]]::new()
                for($i=0;$i -lt $count;$i++){
                    if($element -eq 'NameProperty'){$items.Add((Read-UeName $Reader $Pkg.names))}
                    else{$items.Add($Reader.ReadInt32())}
                }
                $value=$items.ToArray()
            }elseif($count -and $element -eq 'StructProperty' -and $key -in 'ScalarParameterValues','VectorParameterValues','TextureParameterValues','BoneAnimationTracks','StaticMaterials','Materials'){
                if($count -gt 4096){throw 'Too many Unreal parameters'}
                if($Pkg.ue4 -ge 500 -and $Pkg.ue5 -lt 1012){
                    $null=Read-UeName $Reader $Pkg.names
                    if((Read-UeName $Reader $Pkg.names) -ne 'StructProperty'){throw 'Invalid Unreal element tag'}
                    $s.Position+=8;$struct=Read-UeName $Reader $Pkg.names;if($Pkg.ue4 -ge 441){$s.Position+=16}
                    if($Pkg.ue4 -ge 503 -and $Reader.ReadBoolean()){$s.Position+=16}
                }
                $items=[Collections.Generic.List[object]]::new()
                for($i=0;$i -lt $count;$i++){$items.Add((Read-UeFields $Pkg $Reader $stop ($Depth+1)))}
                $value=$items.ToArray()
            }elseif($key -in 'PosKeys','RotKeys','ScaleKeys','TrackToSkeletonMapTable'){
                $value=@{count=$count;offset=[int]$s.Position;bytes=($len-4)}
            }
        }else{$value=Read-UeValue $Pkg $Reader $stop $type $struct $Depth}
        if($s.Position -gt $stop){throw 'Unreal property overread'}
        if($null -ne $value){$fields[$key]=$value}
        $s.Position=$stop
    }
    throw 'Unterminated Unreal property list'
}
function Get-UeFields($Pkg,$Export){
    $r=[IO.BinaryReader]::new([IO.MemoryStream]::new($Pkg.data,$false))
    try{
        $r.BaseStream.Position=$Export.start
        $fields=Read-UeFields $Pkg $r $Export.end
        $Export.tail=[int]$r.BaseStream.Position
        return $fields
    }finally{$r.Dispose()}
}

function Read-UeKeys($Reader,[int]$Width,[int]$Frames,[int]$Limit,[bool]$Header=$true,[int]$Known=0){
    $n=$Known
    if($Header){
        if($Reader.ReadInt32() -ne 4*$Width){throw 'Invalid Unreal raw track stride'}
        $n=$Reader.ReadInt32()
    }
    if($n -lt 0 -or $n -gt $Frames -or $Reader.BaseStream.Position+4*$Width*$n -gt $Limit){throw 'Invalid Unreal raw key count'}
    $values=[single[]]::new($n*$Width)
    $raw=$Reader.ReadBytes($values.Length*4)
    [Buffer]::BlockCopy($raw,0,$values,0,$raw.Length)
    foreach($v in $values){if(![single]::IsFinite($v)){throw 'Nonfinite animation key'}}
    return ,$values
}
function Get-UeAnimation($Pkg,$Fields){
    $tracks=[Collections.Generic.List[object]]::new()
    $r=[IO.BinaryReader]::new([IO.MemoryStream]::new($Pkg.data,$false))
    $frames=[int]$Fields['NumFrames'];$length=[double]$Fields['SequenceLength']
    try{
        $models=@($Pkg.exports|Where-Object type -eq AnimDataModel)
        if($models.Count){
            $model=Get-UeFields $Pkg $models[0]
            $frames=[int]$model['NumberOfFrames']+1
            $length=[double]$model['PlayLength']
            foreach($bone in $model['BoneAnimationTracks']){
                $track=[ordered]@{bone=$bone['Name'];boneIndex=$bone['BoneTreeIndex']}
                $keys=$bone['InternalTrackData']
                foreach($field in 'PosKeys','RotKeys','ScaleKeys'){
                    $width=if($field -eq 'RotKeys'){4}else{3}
                    $view=$keys[$field]
                    if(!$view){$track[$field]=@();continue}
                    if($view.bytes -ne $view.count*4*$width){throw 'Unrecognized animation key layout'}
                    $r.BaseStream.Position=$view.offset
                    $track[$field]=Read-UeKeys $r $width $frames $models[0].end $false $view.count
                }
                $tracks.Add($track)
            }
        }else{
            $names=$Fields['AnimationTrackNames']
            if(!$names -or $names.Count -gt 4096 -or $frames -lt 1 -or $frames -gt 1000000){throw 'Missing UE animation track names or frame count'}
            $count=$names.Count
            $start=$Pkg.main.tail
            # UObject GUID, raw data GUID and strip flags vary across versions.
            # Match the complete track header including its element stride.
            $end=$Pkg.main.end
            $found=$false
            for($off=$start;$off -le [Math]::Min($start+128,$end-12);$off++){
                if([BitConverter]::ToInt32($Pkg.data,$off) -eq $count -and [BitConverter]::ToInt32($Pkg.data,$off+4) -eq 12){
                    $r.BaseStream.Position=$off+4;$found=$true;break
                }
            }
            if(!$found){throw 'No editable raw animation data'}
            for($i=0;$i -lt $count;$i++){
                $track=[ordered]@{bone=$names[$i];PosKeys=(Read-UeKeys $r 3 $frames $end);
                    RotKeys=(Read-UeKeys $r 4 $frames $end);ScaleKeys=(Read-UeKeys $r 3 $frames $end)}
                if(!$track.PosKeys.Length -and !$track.RotKeys.Length){throw 'Missing raw transform keys'}
                $tracks.Add($track)
            }
        }
        if(!$tracks.Count -or $frames -lt 1 -or $frames -gt 1000000 -or ![double]::IsFinite($length) -or $length -lt 0){throw 'Invalid Unreal animation'}
        [ordered]@{frames=$frames;seconds=$length;tracks=$tracks}
    }finally{$r.Dispose()}
}
function Get-UeBones($Pkg){
    $r=[IO.BinaryReader]::new([IO.MemoryStream]::new($Pkg.data,$false))
    $e=$Pkg.main;$s=$r.BaseStream
    try{
        # FReferenceSkeleton contains parent-ordered FMeshBoneInfo entries,
        # followed by one local FTransform per bone. Bounded prefix only.
        for($at=$e.tail;$at -lt [math]::Min($e.end-24,$e.tail+65536);$at++){
            $n=[BitConverter]::ToInt32($Pkg.data,$at)
            if($n -lt 1 -or $n -gt 4096 -or [BitConverter]::ToInt32($Pkg.data,$at+12) -ne -1){continue}
            $s.Position=$at+4;$bones=[Collections.Generic.List[object]]::new()
            try{
                for($i=0;$i -lt $n;$i++){
                    $name=Read-UeName $r $Pkg.names
                    $parent=$r.ReadInt32()
                    if($parent -lt -1 -or $parent -ge $i -or !$name){throw 'Invalid parent'}
                    $null=Read-UeString $r 1024
                    $bones.Add([ordered]@{name=$name;parent=$parent})
                }
                if($r.ReadInt32() -ne $n -or $s.Position+$n*40 -gt $e.end){continue}
                foreach($b in $bones){
                    $b.rotation=Read-UeKeys $r 4 1 $e.end $false 1
                    $b.position=Read-UeKeys $r 3 1 $e.end $false 1
                    $b.scale=Read-UeKeys $r 3 1 $e.end $false 1
                }
                $e.afterBones=[int]$s.Position
                return ,$bones.ToArray()
            }catch{continue}
        }
        throw 'No editable reference skeleton'
    }finally{$r.Dispose()}
}
function Get-UeScene($Pkg){
    $nodes=[Collections.Generic.List[object]]::new()
    foreach($e in $Pkg.exports){
        if($e.type -notin 'StaticMeshComponent','SkeletalMeshComponent','SceneComponent','CameraComponent','PointLightComponent','DirectionalLightComponent'){continue}
        $owner=$Pkg.objects[$e.outer]
        if(!$owner -or !$Pkg.objects.ContainsKey($owner.outer) -or $Pkg.objects[$owner.outer].type -ne 'Level'){continue}
        $a=Get-UeFields $Pkg $owner
        $f=Get-UeFields $Pkg $e
        $id=[string]$e.index
        $label=if($a['ActorLabel']){$a.ActorLabel}else{$owner.name}
        $node=[ordered]@{id=$id;name=$label;type=$e.type;parent='';position=@(0,0,0);rotation=@(0,0,0);scale=@(1,1,1)}
        if($f['AttachParent']){$node.parent=[string]$f.AttachParent}
        if($f['RelativeLocation']){$node.position=$f.RelativeLocation}
        if($f['RelativeRotation']){$node.rotation=$f.RelativeRotation}
        if($f['RelativeScale3D']){$node.scale=$f.RelativeScale3D}
        foreach($k in 'StaticMesh','SkeletalMesh','SkeletalMeshAsset'){
            if($f[$k]){$node.mesh=Get-UeReference $Pkg $f[$k]}
        }
        if($f['OverrideMaterials']){$node.materials=@(foreach($m in $f.OverrideMaterials){Get-UeReference $Pkg $m})}
        $nodes.Add($node)
    }
    return ,$nodes.ToArray()
}
function Get-UeMaterial($Pkg){
    $params=[ordered]@{};$graph=[Collections.Generic.List[object]]::new()
    foreach($e in $Pkg.exports){
        if($e.type -notmatch '^Material(InstanceConstant|EditorOnlyData|Expression.*)?$'){continue}
        $fields=Get-UeFields $Pkg $e
        $props=[ordered]@{}
        foreach($key in $fields.Keys){
            if($key -in 'Material','EditorOnlyData','ThumbnailInfo','MaterialExpressionEditorX','MaterialExpressionEditorY'){continue}
            if($key -in 'ScalarParameterValues','VectorParameterValues','TextureParameterValues'){
                foreach($v in $fields[$key]){
                    $name=if($v['ParameterInfo']){$v.ParameterInfo.Name}else{$v['ParameterName']}
                    if($name){$params[$name]=if($key -eq 'TextureParameterValues'){Get-UeReference $Pkg $v.ParameterValue}else{$v.ParameterValue}}
                }
            }elseif($key -in 'Texture','Parent' -and $fields[$key] -is [int]){
                $props[$key]=Get-UeReference $Pkg $fields[$key]
            }else{$props[$key]=$fields[$key]}
        }
        if($props['ParameterName']){
            if($props.Contains('DefaultValue')){$params[$props.ParameterName]=$props.DefaultValue}
            elseif($props['Texture']){$params[$props.ParameterName]=$props.Texture}
        }
        $graph.Add([ordered]@{id=$e.index;type=$e.type;properties=$props})
    }
    [ordered]@{parameters=$params;expressions=$graph}
}
