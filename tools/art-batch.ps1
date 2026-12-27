#requires -Version 7.7
# Explicit authoring only. All conversions run on numbered, immutable snapshots.
param([Parameter(Mandatory)][ValidateSet('list','inspect','stage','import','pull')][string]$Action,
      [Parameter(Mandatory)][string]$Source,[Parameter(Mandatory)][string]$Name,
      [string[]]$Selection=@(),[string]$Filter,[ValidateRange(0,65536)][int]$Skip=0,[ValidateRange(1,1024)][int]$Take=64,
      [string]$Destination,[ValidateRange(1,65535)][int]$Port=30010)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=Split-Path $PSScriptRoot
. "$root/scripts/guard.ps1"
. "$PSScriptRoot/player-boundary.ps1"
. "$PSScriptRoot/art-catalog.ps1"
if($Name -cnotmatch '\A[a-z][a-z0-9_-]{0,63}\z' -or $Name -match '\A(con|prn|aux|nul|com[0-9]|lpt[0-9])\z'){throw 'Invalid art library name'}
if($Action -notin 'list','inspect' -and !$Destination){throw 'Expected art destination'}
function New-ArtImporter([string]$Work){
    $app=Invoke-BeBuildBin -Wang (Get-Wang) -Root $root -Entry 'packages/asset-library/src/ArtImport.wang' -OutDir "$Work/bin" -RequireOwnership -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 180 -SlotWaitSeconds 30
    return $app.Exe.FullName
}
function Assert-ArtPath([string]$Path){
    $file=Get-Item -LiteralPath $Path -Force
    if($file.Attributes -band [IO.FileAttributes]::ReparsePoint){throw "Linked art input: $Path"}
    if(!$file.PSIsContainer -and !$IsWindows -and $file.UnixStat.ItemType -ne 'File'){throw "Not a regular file: $Path"}
    $parent=if($file.PSIsContainer){$file.Parent}else{$file.Directory}
    while($parent){
        if($parent.Attributes -band [IO.FileAttributes]::ReparsePoint){throw "Linked art parent: $parent"}
        $parent=$parent.Parent
    }
    return $file
}
function Get-ArtDirectory([string]$Path){
    $folder=[IO.Directory]::CreateDirectory($Path)
    if($folder.Attributes -band [IO.FileAttributes]::ReparsePoint){throw "Linked art directory: $Path"}
    $folder.FullName
}
function Get-ArtFiles($Item){
    if(!$Item.PSIsContainer){$Item;return}
    $stack=[Collections.Generic.Stack[IO.DirectoryInfo]]::new()
    $stack.Push($Item)
    $count=0
    while($stack.Count){
        $folder=$stack.Pop()
        foreach($entry in $folder.EnumerateFileSystemInfos()){
            if(++$count -gt 131072){throw 'Too many art paths'}
            if($entry.Name.StartsWith('.') -or $entry.Name.EndsWith('~')){continue}
            if($entry.Attributes -band [IO.FileAttributes]::ReparsePoint){throw "Linked art input: $entry"}
            if($entry -is [IO.DirectoryInfo]){
                if($entry.Name -notin 'Binaries','Intermediate','Saved','DerivedDataCache','node_modules','build','dist'){$stack.Push($entry)}
            }else{$entry}
        }
    }
}

# Only an explicit pull can contact a running, trusted local UE Editor.
# Never launch a project or load a package on behalf of a folder scan.
function Invoke-UnrealRequest([string]$Route,[hashtable]$Body){
    $url="http://127.0.0.1:$Port/remote/object/$Route"
    $payload=[Text.Encoding]::UTF8.GetBytes(($Body|ConvertTo-Json -Depth 6 -Compress))
    Invoke-RestMethod -Uri $url -Method Put -ContentType 'application/json' -Body $payload -NoProxy -MaximumRedirection 0 -ConnectionTimeoutSeconds 5 -OperationTimeoutSeconds 180
}
function Export-UnrealObject([string]$Path,[string]$File){
    if($Path.Length -gt 512 -or $Path -cnotmatch '\A/Game/(?:[\p{L}\p{Nd}_-]+/)*([\p{L}\p{Nd}_-]+)\.\1\z'){
        throw 'Expected a loaded object such as /Game/Props/Chair.Chair'
    }
    $objectName=$Matches[1]
    $info=Invoke-UnrealRequest 'describe' @{objectPath=$Path}
    if($info.Name -cne $objectName -or $info.Class -cnotin '/Script/Engine.StaticMesh','/Script/Engine.SkeletalMesh',
        '/Script/Engine.World','/Script/Engine.AnimSequence','/Script/Engine.Material','/Script/Engine.MaterialInstanceConstant',
        '/Script/LevelSequence.LevelSequence'){throw "Unsupported or unloaded UE object: $Path"}
    $response=Invoke-UnrealRequest 'call' @{
        objectPath='/Script/GLTFExporter.Default__GLTFExporter';functionName='ExportToGLTF';generateTransaction=$false
        parameters=@{Object=$Path;FilePath=$File.Replace('\','/');SelectedActors=@()}
    }
    if($response.ReturnValue -isnot [bool] -or !$response.ReturnValue -or ![IO.File]::Exists($File)){throw "UE glTF export failed: $Path"}
    $info.Class
}

# Cache files are identified by their own digest. Only generated paths are
# dereferenced, including on cache hits. The library verifies them again.
function Read-ArtResult([string]$Path,[string]$Key){
    if(![IO.File]::Exists($Path)){return}
    $item=Get-Item -LiteralPath $Path -Force
    if($item.LinkType -or $item.Length -gt 16KB){throw 'Unexpected art cache record'}
    try {
        $row=[IO.File]::ReadAllText($Path)|ConvertFrom-Json -AsHashtable -DateKind String
        if($row.key -cne $Key){return}
        if($row.kind -cin 'requires_export','source/fbx','source/obj'){return $row}
        if($row.kind -cnotin 'image/png','image/jpeg','image/tga','model/glb','audio/wav','unreal/png','unreal/wav' -and
            $row.kind -cnotmatch '^(unity|godot|unreal)/(scene|material|animation|skeleton)$'){return}
        if($row.sha256 -isnot [string] -or $row.sha256 -cnotmatch '\A[0-9a-f]{64}\z' -or
           $row.ext -isnot [string] -or $row.ext -cnotin 'png','jpeg','glb','wav','asset'){return}
        $file=Get-ArtObject $row
        if([IO.File]::Exists($file) -and !(Get-Item -LiteralPath $file -Force).LinkType -and (Get-BeSha256File $file) -ceq $row.sha256){return $row}
    }catch{return}
}
function Get-ArtObject($Row){
    $folder=Get-ArtDirectory "$store/$($Row.sha256.Substring(0,2))"
    "$folder/$($Row.sha256).$($Row.ext)"
}
function Save-ArtResult($Job,$Row,[string]$Folder){
    $Row.key=$Job.key
    if($Row.kind -cnotin 'requires_export','source/fbx','source/obj'){
        $leaf=$Row.file
        if($leaf -cnotmatch '\Aassets/f[0-9]+\.(png|jpeg|glb|wav|asset)\z'){throw 'Invalid art output path'}
        $Row.ext=$Matches[1]
        if($Row.sha256 -cne (Get-BeSha256File "$Folder/$leaf")){throw 'Art digest mismatch'}
        $object=Get-ArtObject $Row
        if([IO.File]::Exists($object) -and (Get-Item -LiteralPath $object -Force).LinkType){throw 'Linked art cache object'}
        if(![IO.File]::Exists($object) -or (Get-BeSha256File $object) -cne $Row.sha256){
            [IO.File]::Move("$Folder/$leaf",$object,$true)
        }
    }
    $tmp="$Folder/$($Row.id).json"
    [IO.File]::WriteAllText($tmp,($Row|ConvertTo-Json -Compress))
    [IO.File]::Move($tmp,$Job.record,$true)
}
function Invoke-ArtBatch($Jobs,[string]$Exe,[string]$Folder){
    [void][IO.Directory]::CreateDirectory($Folder)
    for($i=0;$i -lt $Jobs.Count;$i++){
        $j=$Jobs[$i]
        [IO.File]::Copy($j.full,"$Folder/f$i.bin")
        if((Get-BeSha256File "$Folder/f$i.bin") -cne $j.digest){throw "Art changed during import: $($j.rel)"}
    }
    [IO.File]::WriteAllText("$Folder/batch.txt",($Jobs.ext -join "`n"))
    Push-Location $Folder
    try{$status=Invoke-BeProcess $Exe @('batch') 300 -SlotWaitSeconds 30 | ConvertFrom-Json -AsHashtable}
    finally{Pop-Location}
    if(!$status.ok){
        $failed=if($status.path -cmatch '^f([0-9]+)$'){$Jobs[[int]$Matches[1]].rel}else{'batch'}
        throw "Art rejected $failed ($($status.error))"
    }
    $rows=Get-Content "$Folder/out/report.json" -Raw|ConvertFrom-Json -AsHashtable -NoEnumerate -DateKind String
    if($rows.Count -ne $Jobs.Count){throw 'Incomplete art batch'}
    for($i=0;$i -lt $Jobs.Count;$i++){
        $j=$Jobs[$i];$row=$rows[$i]
        if($row.id -cne "f$i"){throw 'Art batch order mismatch'}
        Save-ArtResult $j $row "$Folder/out"
        $j.result=$row
    }
}

$lease=New-BeRunCache
try{
    $dir=$lease.FullName
    $pullClass=''
    if($Action -eq 'pull'){
        $file="$dir/export.glb"
        $pullClass=Export-UnrealObject $Source $file
        $inputItem=Assert-ArtPath $file
    }else{
        $inputItem=Assert-ArtPath $Source
        if(!$inputItem.PSIsContainer -and $inputItem.Extension -ieq '.uproject'){
            $inputItem=Assert-ArtPath (Join-Path $inputItem.DirectoryName 'Content')
            if(!$inputItem.PSIsContainer){throw 'Expected a UE Content directory'}
        }elseif(!$inputItem.PSIsContainer -and $inputItem.Name -ieq 'project.godot'){
            $inputItem=Assert-ArtPath $inputItem.DirectoryName
        }
    }
    $catalogSource=Get-ArtSources $inputItem $dir
    if($Action -ceq 'list'){
        $page=[Collections.Generic.List[object]]::new();$total=0
        foreach($entry in $catalogSource.paths.Values){
            if($Filter -and !$entry.path.Contains($Filter,[StringComparison]::OrdinalIgnoreCase)){continue}
            if($total -ge $Skip -and $page.Count -lt $Take){
                $page.Add([ordered]@{id=$entry.id;path=$entry.path;type=$entry.ext;bytes=$entry.bytes})
            }
            $total++
        }
        [ordered]@{format='be.art-list/1';total=$total;skip=$Skip;more=($Skip+$page.Count -lt $total);files=$page}|ConvertTo-Json -Compress -Depth 5
        return
    }
    $base=if(Get-BeInstalledBundle){Get-BeInstalledData}else{$root}
    $buildRoot=Get-ArtDirectory "$base/build"
    $cache=Get-ArtDirectory "$buildRoot/art-cache"
    $store=Get-ArtDirectory "$cache/objects"
    $wang=Get-Wang
    $recipe=Get-BeSha256Text (@(
        Get-BeSha256File $wang
        foreach($part in 'ArtImport','UnrealPackage','PortableAsset','Tga','UnityArchive','Gzip'){
            Get-BeSha256File "$root/packages/asset-library/src/$part.wang"
        }
        Get-BeSha256File "$root/packages/wang-obj/src/lib.wang"
    ) -join ':')
    $documentRecipe=Get-BeSha256Text (@($recipe;foreach($part in 'unreal','catalog','mesh','skin','scenes','batch'){
        Get-BeSha256File "$PSScriptRoot/art-$part.ps1"
    }) -join ':')
    $jobs=[Collections.Generic.SortedDictionary[string,object]]::new([StringComparer]::Ordinal)
    $unique=@{};$pending=[Collections.Generic.List[object]]::new()
    $skipped=$catalogSource.skipped;$stats=@{hits=0;bytes=0L}
    $products=Get-ArtDirectory "$dir/products"
    $null=Get-ArtDirectory "$products/assets"
    function Add-ArtJob($Entry){
        $ext=$Entry.ext;$rel=$Entry.path;$id=$Entry.id
        $info=Assert-ArtPath $Entry.full
        $stats.bytes+=$info.Length
        if($info.Length -lt 1 -or $info.Length -gt 128MB -or $stats.bytes -gt 8GB){throw "Art input exceeds limits: $rel"}
        $digest=Get-BeSha256File $info.FullName
        $native=$ext -in 'uasset','umap','tscn','tres','unity','prefab','mat'
        $version=if($native){$documentRecipe}else{$recipe}
        $key=Get-BeSha256Text "$version/$ext/$digest"
        if(!$unique.ContainsKey($key)){
            $record="$cache/$key.json"
            $result=Read-ArtResult $record $key
            if($result -and $result.Contains('dependencies')){
                foreach($link in $result.dependencies){
                    $target=Get-ArtReference $result.kind.Split('/')[0] $link.ref $catalogSource
                    if(($target -and $link.id -cne $target.id) -or (!$target -and $link.id)){$result=$null;break}
                }
            }
            $job=@{full=$info.FullName;rel=$rel;key=$key;record=$record;ext=$ext;digest=$digest;result=$result;size=$info.Length}
            $unique[$key]=$job
            if($result){$stats.hits++}
            else{
                $product=$null
                if($native){
                    $raw=[IO.File]::ReadAllBytes($info.FullName)
                    if([Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($raw)) -cne $digest){throw "Art changed: $rel"}
                    $product=Convert-ArtDocument $Entry $catalogSource $raw
                }
                if($product){
                    $row=$product.row;$row.id="f$($unique.Count)";$row.file="assets/$($row.id).$($product.ext)"
                    $row.sha256=[Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($product.data))
                    [IO.File]::WriteAllBytes("$products/$($row.file)",$product.data)
                    Save-ArtResult $job $row $products
                    $job.result=$row
                }else{$pending.Add($job)}
            }
        }
        $jobs.Add($rel,@{id=$id;job=$unique[$key];full=$info.FullName})
        $r=$unique[$key].result
        if($r -and $r.Contains('dependencies')){foreach($link in $r.dependencies){if($link.id){$link.id}}}
    }
    Get-ArtPlan $catalogSource $Selection
    if(!$jobs.Count){throw 'No supported art inputs'}
    if($pending.Count){
        $exe=New-ArtImporter $dir
        $i=0
        while($i -lt $pending.Count){
            $start=$i;$size=0L
            while($i -lt $pending.Count -and $i-$start -lt 32 -and $size+$pending[$i].size -le 128MB){$size+=$pending[$i].size;$i++}
            Invoke-ArtBatch ($pending.GetRange($start,$i-$start)) $exe "$dir/batch-$start"
        }
    }
    $out=Get-ArtDirectory "$dir/out"
    $null=Get-ArtDirectory "$out/assets"
    $null=Get-ArtDirectory "$out/sources"
    $catalog=[Collections.Generic.List[object]]::new()
    $files=[Collections.Generic.List[object]]::new()
    $converted=0;$needs=0;$sources=0
    foreach($pair in $jobs.GetEnumerator()){
        $entry=$pair.Value;$j=$entry.job;$r=$j.result
        $id=$entry.id
        $row=[ordered]@{path=$pair.Key;id=$id;kind=$r.kind}
        if($pullClass){$row.path=$Source;$row.class=$pullClass}
        foreach($property in 'class','object','sourceFormat','width','height','ue4','ue5','reason','rgbaSha256','dependencies','nodes','bones','tracks','expressions'){
            if($r.Contains($property)){$row[$property]=$r[$property]}
        }
        if((Get-BeSha256File $entry.full) -cne $j.digest){throw "Art changed during import: $($pair.Key)"}
        $files.Add($row)
        if($r.kind -ceq 'requires_export'){$needs++;continue}
        if($r.kind -in 'source/fbx','source/obj'){
            $sources++;$row.file="sources/$id.$($j.ext)";$row.sha256=$j.digest
            if($Action -eq 'stage'){[IO.File]::Copy($entry.full,"$out/$($row.file)")}
            continue
        }
        if($r.kind -eq 'image/tga' -or $j.ext -in 'uasset','umap','prefab','unity','mat','tscn','tres'){$converted++}
        $row.sha256=$r.sha256
        $leaf="$($r.sha256.Substring(0,2))/$($r.sha256).$($r.ext)"
        if($Action -eq 'stage'){
            $leaf="$id.$($r.ext)"
            [IO.File]::Copy((Get-ArtObject $r),"$out/assets/$leaf")
            if($r.kind -ceq 'image/tga'){
                [IO.File]::Copy($entry.full,"$out/sources/$id.tga")
                $row.original="sources/$id.tga"
            }
            $row.file="assets/$leaf"
        }elseif($Action -ne 'inspect'){$row.file="assets/libraries/$Name/objects/$leaf"}
        $catalog.Add([ordered]@{id=$id;file=$leaf;sha256=$r.sha256})
    }
    $result=[ordered]@{ok=$true;accepted=$catalog.Count;converted=$converted;sources=$sources;skipped=$skipped;
        requiresExport=$needs;processed=($unique.Count-$stats.hits);cached=$stats.hits;unique=$unique.Count}
    $result.unresolved=@($(foreach($file in $files){
        if($file.Contains('dependencies')){foreach($dep in $file.dependencies){if(!$dep.id){$dep.ref}}}
    }) | Sort-Object -Unique)
    if($files.Count -le 64){$result.files=$files}
    if($Action -ne 'inspect'){
        [IO.File]::WriteAllText("$out/report.json",(ConvertTo-Json -InputObject $files -Compress -Depth 5))
        if($catalog.Count){
            [IO.File]::WriteAllText("$out/wang.toml",("[package]`nname = `"$Name`"`nversion = `"1.0.0`"`n"))
            [IO.File]::WriteAllText("$out/wang.assets.json",'{"format":"wang.assets/1","groups":["art"]}')
            [IO.File]::WriteAllText("$out/assets/art.catalog.json",(ConvertTo-Json -InputObject $catalog -Compress))
        }
        if($Action -eq 'stage'){
            if($catalog.Count){$null=& "$PSScriptRoot/asset-library.ps1" -Action verify -Package $out -Group art}
            [IO.Directory]::Move($out,$Destination)
            $result.directory=$Destination
        }else{
            if(!$catalog.Count){throw 'No portable assets. Export via Unreal Editor or use be art pull for a loaded mesh or level.'}
            if($needs){throw "Unresolved UE assets ($needs). Use be art stage to review the supported subset before replacing a library."}
            $result.library=& "$PSScriptRoot/asset-library.ps1" -Action import -Package $out -Group art -Project $Destination -ArtObjectRoot $store -MergeArt:([bool]$Selection.Count) | ConvertFrom-Json -AsHashtable
        }
    }
    $result|ConvertTo-Json -Compress -Depth 8
}finally{Close-BeRunCache $lease}
