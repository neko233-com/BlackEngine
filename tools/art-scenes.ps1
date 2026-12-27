#requires -Version 7.7
# Data-only Unity YAML and Godot text resources. Local transforms stay in
# source space. Code, callbacks and project-specific properties are ignored.
function Get-ArtNumber([string]$Value){
    $n=0.0
    if(![double]::TryParse($Value,[Globalization.NumberStyles]::Float,[cultureinfo]::InvariantCulture,[ref]$n) -or ![double]::IsFinite($n)){throw "Invalid scene number $Value"}
    return $n
}
function Get-UnityVector([string]$Value,[string]$Axes='xyz'){
    $numbers=[Collections.Generic.List[double]]::new()
    foreach($axis in $Axes.ToCharArray()){
        if($Value -notmatch "(?:\{|,)\s*$axis\s*:\s*([^,}]+)"){throw "Incomplete Unity vector $Value"}
        $numbers.Add((Get-ArtNumber $Matches[1]))
    }
    return ,$numbers.ToArray()
}
function Get-UnityId([string]$Value){
    if($Value -match 'fileID:\s*(-?\d+)'){return $Matches[1]}
    return ''
}
function Get-UnityRef([string]$Value){
    if($Value -match 'guid:\s*([0-9A-Fa-f]{32})'){return $Matches[1].ToLowerInvariant()}
    return ''
}
function Get-ArtNode([string]$Id,[string]$Name,[string]$Type){
    [ordered]@{id=$Id;name=$Name;type=$Type;parent='';position=@(0,0,0);rotation=@(0,0,0);scale=@(1,1,1);active=$true}
}
function Get-UnityArt([string]$Text,[string]$Extension){
    $docs=[ordered]@{};$current=$null
    $references=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $parameters=[ordered]@{};$slot=''
    foreach($line in $Text.Replace("`r",'').Split("`n")){
        if($line -cmatch '^--- !u!(\d+) &(-?\d+)(?: stripped)?\s*$'){
            $id=$Matches[2]
            if($docs.Contains($id) -or $docs.Count -ge 65536){throw 'Repeated or excessive Unity object IDs'}
            $current=@{class=$Matches[1];id=$id;materials=[Collections.Generic.List[string]]::new()}
            $docs[$id]=$current;$slot='';continue
        }
        if(!$current -or $current.class -eq '114'){continue}
        if($line -match '^  (\w+):\s*(.*)$'){
            $key=$Matches[1];$value=$Matches[2]
            if($key -in 'm_Name','m_GameObject','m_Father','m_LocalPosition','m_LocalRotation','m_LocalScale','m_IsActive','m_Mesh','m_Sprite','m_SourcePrefab','m_Enabled','m_AnchoredPosition','m_SizeDelta','m_Controller'){
                $current[$key]=$value
            }
            $slot=$key
        }
        if($line -match '^    m_TransformParent:\s*(.+)'){$current.m_Father=$Matches[1]}
        if($current.class -eq '21' -and $line -match '^\s+- ([_a-zA-Z0-9]+):\s*(.*)$'){
            $slot=$Matches[1];$value=$Matches[2]
            if($value -match '^\{r:'){$parameters[$slot]=Get-UnityVector $value rgba}
            elseif($value -match '^[-+.0-9eE]+$'){$parameters[$slot]=Get-ArtNumber $value}
        }
        $ref=Get-UnityRef $line
        if($ref -and $ref -notmatch '^0{16}[ef]?0+$'){
            [void]$references.Add($ref)
            if($slot -eq 'm_Materials'){$current.materials.Add($ref)}
            if($current.class -eq '21' -and $line -match 'm_Texture:'){$parameters[$slot]=$ref}
        }
    }
    if(!$docs.Count){throw 'Expected a text-serialized Unity asset'}
    if($Extension -eq 'mat'){
        if(!($docs.Values|Where-Object class -eq 21)){throw 'Expected a Unity Material'}
        return [ordered]@{kind='material';engine='unity';references=@($references);parameters=$parameters}
    }
    $nodes=[ordered]@{};$parents=@{}
    foreach($part in $docs.Values){
        if($part.class -eq '1'){
            $n=Get-ArtNode $part.id ([string]$part["m_Name"]).Trim('"') 'GameObject'
            $n.active=$part["m_IsActive"] -ne '0';$nodes[$part.id]=$n
        }elseif($part.class -in '4','224'){
            $parents[$part.id]=Get-UnityId $part["m_GameObject"]
        }elseif($part.class -eq '1001'){
            $n=Get-ArtNode $part.id 'PrefabInstance' 'PrefabInstance'
            $n.instance=Get-UnityRef $part["m_SourcePrefab"]
            $nodes[$part.id]=$n
        }
    }
    foreach($part in $docs.Values){
        $id=Get-UnityId $part["m_GameObject"]
        if($part.class -eq '1001'){$id=$part.id}
        if(!$nodes.Contains($id)){continue}
        $n=$nodes[$id]
        if($part.class -in '4','224','1001'){
            $parent=Get-UnityId $part["m_Father"]
            if($parent -and $parent -ne '0'){
                if(!$parents[$parent]){throw "Unresolved Unity parent $parent"}
                $n.parent=$parents[$parent]
            }
            if($part["m_LocalPosition"]){$n.position=Get-UnityVector $part["m_LocalPosition"]}
            if($part["m_LocalRotation"]){$n.rotation=Get-UnityVector $part["m_LocalRotation"] xyzw}
            if($part["m_LocalScale"]){$n.scale=Get-UnityVector $part["m_LocalScale"]}
            if($part["m_AnchoredPosition"]){$n.anchor=Get-UnityVector $part["m_AnchoredPosition"] xy}
            if($part["m_SizeDelta"]){$n.size=Get-UnityVector $part["m_SizeDelta"] xy}
        }
        if($part["m_Mesh"]){
            $n.mesh=Get-UnityRef $part["m_Mesh"]
            if(!$n.mesh -or $n.mesh -match '^0{16}'){
                $n.mesh=switch(Get-UnityId $part["m_Mesh"]){'10202'{'cube'} '10209'{'plane'} '10210'{'plane'} default{''}}
            }
        }
        if($part["m_Sprite"]){$n.sprite=Get-UnityRef $part["m_Sprite"]}
        if($part.materials.Count){$n.materials=$part.materials.ToArray()}
    }
    if(!$nodes.Count){throw 'No Unity GameObjects or Prefab instances'}
    [ordered]@{kind='scene';engine='unity';nodes=@($nodes.Values);references=@($references)}
}
function Get-GodotAttr([string]$Line,[string]$Key){
    if($Line -cmatch "(?:^|\s)$Key=(?:`"([^`"]*)`"|([^\s\]]+))"){
        if($Matches.ContainsKey(1)){return $Matches[1]}
        return $Matches[2]
    }
    return ''
}
function Get-GodotValues([string]$Value){
    $data=$Value.Substring($Value.IndexOf('(')+1).TrimEnd(')')
    $list=@(foreach($token in $data.Split(',')){Get-ArtNumber $token.Trim()})
    if($list.Count -notin 2,3,4,6,12){throw 'Invalid Godot vector'}
    return ,$list
}
function Get-GodotArt([string]$Text){
    if($Text -notmatch '^\s*\[gd_(scene|resource)\b'){throw 'Expected a text Godot scene or resource'}
    $external=@{};$sub=[ordered]@{};$nodes=[ordered]@{};$doc=[ordered]@{};$item=$null
    $refs=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach($rawLine in $Text.Replace("`r",'').Split("`n")){
        $line=$rawLine.Trim()
        if($line.StartsWith('[')){
            $item=$null;$type=Get-GodotAttr $line type;$id=Get-GodotAttr $line id
            if($line.StartsWith('[ext_resource ')){
                if(!$id -or $external.ContainsKey($id)){throw "Invalid Godot external ID $id"}
                $external[$id]=Get-GodotAttr $line path
            }elseif($line.StartsWith('[sub_resource ')){
                if(!$id -or $sub.Contains($id)){throw "Invalid Godot subresource $id"}
                $item=[ordered]@{type=$type};$sub[$id]=$item
            }elseif($line -eq '[resource]'){$item=$doc}
            elseif($line.StartsWith('[node ')){
                $name=Get-GodotAttr $line name;$parent=Get-GodotAttr $line parent
                $path=if(!$parent){'.'}elseif($parent -eq '.'){$name}else{"$parent/$name"}
                if(!$name -or $nodes.Contains($path) -or $nodes.Count -ge 32768){throw "Invalid Godot node $path"}
                $item=Get-ArtNode $path $name $type
                $item.parent=$parent;$nodes[$path]=$item
                if($line -match 'instance=ExtResource\(\s*"?([^" )]+)'){
                    $item.instance=$external[$Matches[1]]
                    if(!$item.instance){throw 'Missing Godot instance'}
                    [void]$refs.Add($item.instance)
                }
            }
            continue
        }
        if($null -eq $item -or $line -notmatch '^([\w/]+)\s*=\s*(.+)$'){continue}
        $key=$Matches[1];$value=$Matches[2]
        if($key -notin 'position','translation','rotation','rotation_degrees','scale','transform','quaternion','visible','size','mesh','texture','material','material_override','albedo_color','albedo_texture','metallic','roughness','modulate','color','normal_texture','emission','resource_name'){continue}
        if($value -match '^ExtResource\(\s*"?([^" )]+)'){
            $ref=$external[$Matches[1]];if(!$ref){throw 'Unresolved Godot external resource'}
            $item[$key]=$ref;[void]$refs.Add($ref)
        }elseif($value -match '^SubResource\(\s*"?([^" )]+)'){
            $item[$key]='#'+$Matches[1]
        }elseif($value -match '^(Vector[234]|Transform(2D|3D)?|Color|Quaternion)\('){
            $vec=Get-GodotValues $value
            if($key -eq 'transform'){
                $item.transform=$vec
                if($vec.Count -eq 12){$item.position=$vec[9..11]}
                elseif($vec.Count -eq 6){$item.position=$vec[4..5]}
                else{throw 'Invalid Godot transform'}
            }elseif($key -eq 'translation'){$item.position=$vec}
            else{$item[$key]=$vec}
        }elseif($value -in 'true','false'){$item[$key]=$value -eq 'true'}
        elseif($value -match '^[-+.0-9eE]+$'){$item[$key]=Get-ArtNumber $value}
    }
    if(!$nodes.Count -and !$doc.Count -and !$sub.Count){throw 'No supported Godot content'}
    $kind=if($nodes.Count){'scene'}else{'material'}
    [ordered]@{kind=$kind;engine='godot';nodes=@($nodes.Values);resources=$sub;parameters=$doc;references=@($refs)}
}
