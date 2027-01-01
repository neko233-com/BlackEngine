#requires -Version 7.7
# Decode once per source, encode once per target and distinct slice. Cache
# records are immutable by content; no active-platform marker lives in assets/.
function Get-BeLayerKey([string]$Text) {
    [Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($Text)))
}

function Read-BeLayerCache([string]$Path,[long]$Max) {
    if (!$Path -or $Rebuild) {return}
    Assert-BeTextureScope $Path
    $blob=[IO.FileInfo]::new($Path)
    $hash=[IO.FileInfo]::new("$Path.sha256")
    if (!$blob.Exists -or !$hash.Exists -or $blob.Length -gt $Max -or $hash.Length -ne 64) {return}
    if (($blob.Attributes -bor $hash.Attributes -bor $blob.Directory.Attributes) -band [IO.FileAttributes]::ReparsePoint) {
        throw 'Unexpected cache link'
    }
    $data=[IO.File]::ReadAllBytes($Path)
    if ([Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($data)) -ceq [IO.File]::ReadAllText($hash.FullName)) {
        return ,$data
    }
}
function Save-BeLayerCache([string]$Path,[byte[]]$Data,[ref]$Changed) {
    if (!$Path) {return}
    $hash=[Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($Data))
    Write-BeTextureFile $Path $Data $Changed
    Write-BeTextureFile "$Path.sha256" ([Text.Encoding]::ASCII.GetBytes($hash))
}
function Get-BeLayerPath([string]$Dir,[string]$Group,[string]$Key) {
    if (!$Dir) {return ''}
    $folder=Join-Path $Dir $Group
    Assert-BeTextureScope $folder
    foreach ($p in $Dir,$folder) {
        if ([IO.Path]::Exists($p) -and ([IO.File]::GetAttributes($p) -band [IO.FileAttributes]::ReparsePoint)) {throw "Unexpected cache link: $p"}
    }
    Join-Path $folder "$Key.betex"
}

function Get-BeTexturePolicy([string]$Target,[string[]]$Paths) {
    if (!$Target) {return 'rgba8'}
    $settings=New-BeTextureSettings
    if ($Target -cnotin $settings.Keys) {throw "Unsupported texture target: $Target"}
    $format=$settings[$Target]
    # One GPU array must have one pixel format. A lossless override on the
    # descriptor or any of its layers preserves all layers without loss.
    foreach ($path in $Paths) {
        $meta="$path.meta"
        if (![IO.Path]::Exists($meta)) {continue}
        $file=Get-BeTextureFile $meta
        if ($file.Length -gt 1024) {throw "Oversized metadata: $meta"}
        $record=ConvertFrom-BeAssetMeta ([IO.File]::ReadAllText($meta,[Text.UTF8Encoding]::new($false,$true))) $meta
        if ($record.texture -and $record.texture[$Target] -ceq 'rgba8') {$format='rgba8'}
    }
    return $format
}
function Invoke-BeBlockCook($Missing,[int]$Width,[int]$Height,[string]$Format) {
    $root=Split-Path $PSScriptRoot
    $wang=Get-Wang
    $run=New-BeRunCache
    $sandbox=$env:WANG_SANDBOX
    try {
        $work=$run.FullName
        Assert-BeTextureScope $work
        for ($i=0;$i -lt $Missing.Count;$i++) {
            [IO.File]::WriteAllBytes("$work/$i.rgba",$Missing[$i].pixels)
        }
        Push-Location -LiteralPath $root
        try {
            $app=Invoke-BeBuildBin -Wang $wang -Root $root -Entry 'src/tools/CookBlocks.wang' -OutDir "$work/bin" -RequireOwnership -TimeoutSeconds 300 -SlotWaitSeconds 30 -ExtraArgs @('--backend','native','--no-plugins')
        } finally {Pop-Location}
        Push-Location -LiteralPath $work
        try {
            if ($sandbox) {$env:WANG_SANDBOX=$work}
            $status=Invoke-BeProcess $app.Exe.FullName @($Format,"$Width","$Height","$($Missing.Count)") 600 -SlotWaitSeconds 30
            if ("$status" -cne 'BLOCKS_OK') {throw 'Block encoder did not complete'}
        } finally {if ($sandbox) {$env:WANG_SANDBOX=$sandbox}; Pop-Location}
        $stride=16*(($Width+3) -shr 2)*(($Height+3) -shr 2)
        for ($i=0;$i -lt $Missing.Count;$i++) {
            $payload=[IO.File]::ReadAllBytes("$work/$i.blocks")
            if ($payload.Length -ne $stride) {throw 'Block encoder returned incorrect byte count'}
            $Missing[$i].blocks=$payload
            Save-BeLayerCache $Missing[$i].cache $payload
        }
    } finally {Close-BeRunCache $run}
}

function Get-BeBlockRecipe([string]$Format) {
    $codec = switch -CaseSensitive ($Format) {
        'astc' { 'core/TextureAstc','core/TextureAstcWeights','core/TextureAstcColor' }
        'bc7'  { 'core/TextureBc7','core/TextureBc7Tables' }
        default { throw "Unknown block encoder: $Format" }
    }
    foreach ($impl in @('tools/CookBlocks','assets/TexturePack','core/Image') + $codec){
      Get-BeSha256File "$PSScriptRoot/../src/$impl.wang"
    }
}
function Get-BeEncodedLayers([byte[]]$Raw,[string]$Format,[string]$Dir,$Stats) {
    if ($Format -ceq 'rgba8') {return ,$Raw}
    $w=[int][BitConverter]::ToUInt16($Raw,4)
    $h=[int][BitConverter]::ToUInt16($Raw,6)
    $depth=[int][BitConverter]::ToUInt32($Raw,8)
    if ($Raw[3] -eq 49) {$h=$depth;$depth=1}
    $recipe=@('GPU-blocks/1';$Format;$w;$h;Get-BeSha256File (Get-Wang)
        Get-BeBlockRecipe $Format
    ) -join ':'
    $size=$w*$h*4
    $stride=16*(($w+3) -shr 2)*(($h+3) -shr 2)
    $layers=[Collections.Generic.List[object]]::new()
    $missing=[Collections.Generic.List[object]]::new()
    $seen=@{}
    for($i=0;$i -lt $depth;$i++){
        $pixels=[byte[]]::new($size)
        [Array]::Copy($Raw,12+$i*$size,$pixels,0,$size)
        $key=Get-BeLayerKey ($recipe+':'+[Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($pixels)))
        if (!$seen.ContainsKey($key)){
            $path=Get-BeLayerPath $Dir $Format $key
            $cached=Read-BeLayerCache $path $stride
            $entry=@{cache=$path;pixels=$pixels;blocks=$cached}
            if (!$cached -or $cached.Length -ne $stride){$missing.Add($entry)}
            $seen[$key]=$entry
        }
        $layers.Add($seen[$key])
    }
    $Stats.encoded=$missing.Count
    if($missing.Count){Invoke-BeBlockCook $missing $w $h $Format}
    $magic=if($Format -ceq 'astc'){'BTA4'}else{'BTB7'}
    $data=[byte[]]::new(12+$stride*$depth)
    [Text.Encoding]::ASCII.GetBytes($magic).CopyTo($data,0)
    [BitConverter]::GetBytes([uint16]$w).CopyTo($data,4)
    [BitConverter]::GetBytes([uint16]$h).CopyTo($data,6)
    [BitConverter]::GetBytes([uint32]$depth).CopyTo($data,8)
    for($i=0;$i -lt $depth;$i++){$layers[$i].blocks.CopyTo($data,12+$stride*$i)}
    return ,$data
}

function Get-BeRawLayers([string[]]$Files,$Hashes,[string]$Dir,$Stats,[switch]$WideEmbeddedPng) {
    $recipe=(Get-BeTextureRecipe) -join ':'
    if ($WideEmbeddedPng) {
        if ($Files.Count -ne 1 -or [IO.Path]::GetExtension($Files[0]) -ine '.png') { throw 'WideEmbeddedPng requires one PNG source' }
        $recipe+=':wide-embedded-png/1:'+(Get-BeSha256File "$PSScriptRoot/../src/tools/WidePng.wang")+':'+(Get-BeSha256File "$PSScriptRoot/../src/tools/CookWidePng.wang")
    }
    $seen=@{};$ordered=[Collections.Generic.List[object]]::new()
    $miss=[Collections.Generic.List[object]]::new()
    foreach($file in $Files){
        $key=Get-BeLayerKey ($recipe+':'+[IO.Path]::GetExtension($file).ToLowerInvariant()+':'+$Hashes[$file])
        if(!$seen.ContainsKey($key)){
            $path=Get-BeLayerPath $Dir 'raw' $key
            $maxRaw=if($WideEmbeddedPng){33554444}else{12+[Math]::Floor(16777216/$Files.Count)}
            $bytes=Read-BeLayerCache $path $maxRaw
            if($bytes){
                $wide=if($WideEmbeddedPng){@{WideEmbeddedPng=$true;EmbeddedPlatform='windows'}}else{@{}}
                try{& "$PSScriptRoot/update-player.ps1" -Texture -ValidatePayload $bytes @wide}
                catch{$bytes=$null}
                if($bytes -and $bytes[3] -ne 49){$bytes=$null}
            }
            $entry=@{source=$file;cache=$path;raw=$bytes}
            if(!$bytes){$miss.Add($entry)}
            $seen[$key]=$entry
        }
        $ordered.Add($seen[$key])
    }
    $Stats.decoded=$miss.Count
    if($miss.Count){
        $paths=@(foreach($item in $miss){$item.source})
        $decoded=Invoke-BeTextureCook $paths $Hashes -WideEmbeddedPng:$WideEmbeddedPng
        if ($miss.Count -eq 1){$miss[0].raw=$decoded}
        else{
            $w=[BitConverter]::ToUInt16($decoded,4);$h=[BitConverter]::ToUInt16($decoded,6)
            $size=4*$w*$h
            for($i=0;$i -lt $miss.Count;$i++){
                $row=[byte[]]::new(12+$size)
                [Text.Encoding]::ASCII.GetBytes('BTX1').CopyTo($row,0)
                [BitConverter]::GetBytes([uint32]$w).CopyTo($row,4)
                [BitConverter]::GetBytes([uint32]$h).CopyTo($row,8)
                [Array]::Copy($decoded,12+$i*$size,$row,12,$size)
                $miss[$i].raw=$row
            }
        }
        foreach($item in $miss){Save-BeLayerCache $item.cache $item.raw}
    }
    if ($ordered.Count -eq 1){return ,$ordered[0].raw}
    $w=[BitConverter]::ToUInt32($ordered[0].raw,4);$h=[BitConverter]::ToUInt32($ordered[0].raw,8)
    $size=4*$w*$h
    if ($size*$ordered.Count -gt 16777216){throw 'Texture array exceeds 4M texels'}
    $data=[byte[]]::new(12+$size*$ordered.Count)
    [Text.Encoding]::ASCII.GetBytes('BTX2').CopyTo($data,0)
    [BitConverter]::GetBytes([uint16]$w).CopyTo($data,4)
    [BitConverter]::GetBytes([uint16]$h).CopyTo($data,6)
    [BitConverter]::GetBytes([uint32]$ordered.Count).CopyTo($data,8)
    for($i=0;$i -lt $ordered.Count;$i++){
        $row=$ordered[$i].raw
        if ([BitConverter]::ToUInt32($row,4) -ne $w -or [BitConverter]::ToUInt32($row,8) -ne $h){throw 'Texture layer dimensions differ'}
        [Array]::Copy($row,12,$data,12+$size*$i,$size)
    }
    return ,$data
}
