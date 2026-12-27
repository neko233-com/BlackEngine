#requires -Version 7.7
# Extract a bounded, unencrypted editor payload. No native DLL or editor.
function Get-UeSourceBytes($Pkg) {
    $raw=$Pkg.data;$base=$Pkg.bulk
    if($raw.Length-$base -lt 8){return}
    $tag=[BitConverter]::ToUInt32($raw,$base)
    if($tag -eq 0x626375b7){
        if($raw.Length-$base -lt 64 -or $raw[$base+8]){return}
        $n=[Net.IPAddress]::NetworkToHostOrder([BitConverter]::ToInt64($raw,$base+16))
        $total=[Net.IPAddress]::NetworkToHostOrder([BitConverter]::ToInt64($raw,$base+24))
        if($n -lt 1 -or $n -gt 128MB -or $total -ne $n+64 -or $total -gt $raw.Length-$base){throw 'Invalid editor buffer'}
        $out=[byte[]]::new($n)
        [Array]::Copy($raw,($base+64),$out,0,$n)
        return ,$out
    }
    if($tag -ne 2653586369L){
        $out=[byte[]]::new($raw.Length-$base)
        [Array]::Copy($raw,$base,$out,0,$out.Length)
        return ,$out
    }
    if($raw.Length-$base -lt 48){return}
    $chunk=[BitConverter]::ToInt64($raw,$base+8);$stored=[BitConverter]::ToInt64($raw,$base+16)
    $n=[BitConverter]::ToInt64($raw,$base+24)
    if($chunk -lt 4096 -or $chunk -gt 1MB -or $stored -lt 1 -or $n -lt 1 -or $n -gt 128MB){throw 'Invalid Unreal block limits'}
    $blocks=[int][math]::Ceiling($n/$chunk)
    $at=$base+32+16*$blocks
    if($stored -gt $raw.Length-$at){throw 'Truncated Unreal compressed payload'}
    $end=$at+$stored;$dst=[byte[]]::new($n);$to=0
    for($k=0;$k -lt $blocks;$k++){
        $z=[BitConverter]::ToInt64($raw,$base+32+16*$k);$len=[BitConverter]::ToInt64($raw,$base+40+16*$k)
        if($z -lt 8 -or $z -gt $end-$at -or $len -ne [math]::Min([long]$chunk,[long]($n-$to))){throw 'Unreal block size mismatch'}
        $stream=[IO.MemoryStream]::new($raw,$at,$z,$false)
        $decoder=[IO.Compression.ZLibStream]::new($stream,[IO.Compression.CompressionMode]::Decompress)
        try{$decoder.ReadExactly($dst,$to,$len);if($decoder.ReadByte() -ne -1){throw 'Unreal compression overflow'}}
        finally{$decoder.Dispose();$stream.Dispose()}
        $at+=$z;$to+=$len
    }
    if($at -ne $end){throw 'Unreal compression trailer'}
    return ,$dst
}
function Get-UeArray($Reader,[int]$Width,[int]$Max) {
    $count=$Reader.ReadInt32()
    $start=$Reader.BaseStream.Position
    if($count -lt 0 -or $count -gt $Max -or $count*$Width -gt $Reader.BaseStream.Length-$start){throw 'Invalid Unreal mesh array'}
    $Reader.BaseStream.Position+=$count*$Width
    @{start=[int]$start;n=$count}
}
function Read-UeRawMesh($r){
    $version=$r.ReadInt32()
    if($version -notin 1,2 -or $r.ReadInt32()){throw 'Unsupported RawMesh version'}
    $slots=Get-UeArray $r 4 1000000
    $smooth=Get-UeArray $r 4 $slots.n
    $pos=Get-UeArray $r 12 3000000
    $indices=Get-UeArray $r 4 3000000
    if(!$slots.n -or $slots.n -ne $smooth.n -or $indices.n -ne 3*$slots.n -or $pos.n -lt 3){throw 'Invalid RawMesh topology'}
    foreach($i in 0..2){$normal=Get-UeArray $r 12 $indices.n}
    $uv=Get-UeArray $r 8 $indices.n
    foreach($i in 1..7){$null=Get-UeArray $r 8 $indices.n}
    $null=Get-UeArray $r 4 $indices.n
    if($version -ge 1){$null=Get-UeArray $r 4 65536}
    @{vertices=$pos;indices=$indices;normal=$normal;uv=$uv;slots=$slots;count=$indices.n;source='RawMesh'}
}
function Read-DenseSet($Reader,[int]$Cap){
    $n=$Reader.ReadInt32()
    if($n -lt 1 -or $n -gt $Cap){throw 'MeshDescription element count'}
    for($i=0;$i -lt $n;$i+=32){
        $bits=$Reader.ReadUInt32()
        $want=[uint32]([math]::Pow(2,[math]::Min(32,$n-$i))-1)
        if(($bits -band $want) -ne $want){throw 'Sparse MeshDescription elements unsupported'}
    }
    $n
}
function Read-MeshAttribute([byte[]]$Data,[string]$Text,[string]$Name,[int]$Width,[int]$Count,[int]$Start){
    $offset=$Text.IndexOf($Name,$Start,[StringComparison]::Ordinal)
    if($offset -lt 4){return @{n=0}}
    $len=[BitConverter]::ToInt32($Data,$offset-4)
    $p=$offset+$len
    if($len -lt $Name.Length+1 -or $len -gt $Name.Length+2 -or $p+20 -gt $Data.Length -or $Data[$p-1] -or
       [BitConverter]::ToInt32($Data,$p+4) -ne $Count -or [BitConverter]::ToInt32($Data,$p+8) -lt 1 -or
       [BitConverter]::ToInt32($Data,$p+12) -ne $Width -or [BitConverter]::ToInt32($Data,$p+16) -ne $Count -or
       $Width*$Count -gt $Data.Length-$p-20){throw "Invalid MeshDescription attribute $Name"}
    @{start=$p+20;n=$Count}
}
function Read-UeMeshDescription($r,[byte[]]$Data){
    $nv=Read-DenseSet $r 3000000
    $ni=Read-DenseSet $r 3000000
    $indices=@{start=[int]$r.BaseStream.Position;n=$ni}
    $r.BaseStream.Position+=4*$ni
    $ne=Read-DenseSet $r 3000000
    $r.BaseStream.Position+=8*$ne
    $nf=Read-DenseSet $r 1000000
    $text=[Text.Encoding]::Latin1.GetString($Data)
    $pos=Read-MeshAttribute $Data $text Position 12 $nv $r.BaseStream.Position
    if(!$pos.n){throw 'Missing MeshDescription positions'}
    $uv=Read-MeshAttribute $Data $text TextureCoordinate 8 $ni $pos.start
    $normal=Read-MeshAttribute $Data $text Normal 12 $ni $pos.start
    # Dense triangle polygons end with one sparse triangle array and a
    # zero-column triangle attribute set. Each row binds 3 corners and a polygon.
    $from=$Data.Length-8-16*$nf-4-4*[int][math]::Ceiling($nf/32)
    if($from -le $pos.start -or [BitConverter]::ToInt32($Data,$Data.Length-8) -ne $nf -or [BitConverter]::ToInt32($Data,$Data.Length-4)){throw 'Unsupported MeshDescription topology'}
    $r.BaseStream.Position=$from
    if((Read-DenseSet $r $nf) -ne $nf){throw 'MeshDescription triangle count mismatch'}
    @{vertices=$pos;indices=$indices;normal=$normal;uv=$uv;count=3*$nf;triangles=[int]$r.BaseStream.Position;source='MeshDescription'}
}
function Convert-UeMesh($Pkg) {
    $b=Get-UeSourceBytes $Pkg
    if(!$b -or $b.Length -lt 48){throw 'Missing static mesh source data'}
    $reader=[IO.BinaryReader]::new([IO.MemoryStream]::new($b,$false))
    try{
        $m=if([BitConverter]::ToInt32($b,0) -in 1,2 -and ![BitConverter]::ToInt32($b,4)){Read-UeRawMesh $reader}else{Read-UeMeshDescription $reader $b}
    }finally{$reader.Dispose()}
    $n=$m.count;$points=$m.vertices;$indices=$m.indices
    $norm=$m.normal.n -eq $indices.n;$tex=$m.uv.n -eq $indices.n
    $stride=12+12*[int]$norm+8*[int]$tex
    if($n*$stride -gt 64MB){throw 'Expanded GLB exceeds model budget'}
    $binary=[byte[]]::new($n*$stride);$min=@(1e30,1e30,1e30);$max=@(-1e30,-1e30,-1e30)
    for($corner=0;$corner -lt $n;$corner++){
        $i=$corner
        if($m.ContainsKey('triangles')){
            $i=[BitConverter]::ToInt32($b,$m.triangles+16*[int][math]::Floor($corner/3)+4*($corner%3))
            if($i -lt 0 -or $i -ge $indices.n){throw 'Invalid vertex instance'}
        }
        $vertex=[BitConverter]::ToInt32($b,$indices.start+4*$i)
        if($vertex -lt 0 -or $vertex -ge $points.n){throw 'Invalid Unreal vertex index'}
        $at=$corner*$stride
        # UE (forward,right,up) centimetres to glTF (right,up,back) metres.
        for($axis=0;$axis -lt 3;$axis++){
            $off=(($axis+1)%3)*4;$sign=if($axis -eq 2){-1}else{1}
            $v=[single]([BitConverter]::ToSingle($b,$points.start+12*$vertex+$off)*$sign*0.01)
            if(![single]::IsFinite($v)){throw 'Invalid mesh position'}
            [BitConverter]::GetBytes($v).CopyTo($binary,$at+$axis*4)
            if($v -lt $min[$axis]){$min[$axis]=$v}
            if($v -gt $max[$axis]){$max[$axis]=$v}
            if($norm){
                $v=[single]([BitConverter]::ToSingle($b,$m.normal.start+12*$i+$off)*$sign)
                if(![single]::IsFinite($v)){throw 'Invalid mesh normal'}
                [BitConverter]::GetBytes($v).CopyTo($binary,$at+12+$axis*4)
            }
        }
        if($tex){[Array]::Copy($b,$m.uv.start+8*$i,$binary,$at+$stride-8,8)}
    }
    $attrs=[ordered]@{POSITION=0}
    $accessors=@([ordered]@{bufferView=0;componentType=5126;count=$n;type='VEC3';min=$min;max=$max})
    if($norm){$attrs.NORMAL=$accessors.Count;$accessors+=[ordered]@{bufferView=0;byteOffset=12;componentType=5126;type='VEC3';count=$n}}
    if($tex){$attrs.TEXCOORD_0=$accessors.Count;$accessors+=[ordered]@{bufferView=0;byteOffset=$stride-8;componentType=5126;type='VEC2';count=$n}}
    $doc=[ordered]@{asset=[ordered]@{version='2.0';generator='BlackEngine'};scene=0
        scenes=@([ordered]@{nodes=@(0)});nodes=@([ordered]@{mesh=0})
        meshes=@([ordered]@{name=$Pkg.main.name;primitives=@([ordered]@{attributes=$attrs;mode=4})})
        buffers=@([ordered]@{byteLength=$binary.Length})
        bufferViews=@([ordered]@{buffer=0;byteLength=$binary.Length;byteStride=$stride;target=34962});accessors=$accessors}
    Write-ArtGlb $doc $binary
}
