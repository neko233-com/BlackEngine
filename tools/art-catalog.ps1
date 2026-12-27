#requires -Version 7.7
. "$PSScriptRoot/art-scenes.ps1"
. "$PSScriptRoot/art-unreal.ps1"
. "$PSScriptRoot/art-mesh.ps1"
. "$PSScriptRoot/art-skin.ps1"

function Get-ArtId([string]$Path){'u'+(Get-BeSha256Text $Path).Substring(0,32)}
function Get-ArtSources($InputItem,[string]$Work){
    $paths=[Collections.Generic.SortedDictionary[string,object]]::new([StringComparer]::Ordinal)
    $ids=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    $skipCount=0
    $rootFile=''
    $archive=$InputItem.Extension -ieq '.unitypackage'
    if($archive){
        if($InputItem.Length -gt 128MB){throw 'Unity package too large'}
        $scratch=Get-ArtDirectory "$Work/unity"
        [IO.File]::Copy($InputItem.FullName,"$scratch/input.bin")
        $cli=New-ArtImporter $Work
        $mode=if($Action -eq 'list'){'list'}else{'archive'}
        Push-Location $scratch
        try{$reply=Invoke-BeProcess $cli @($mode) 300 -SlotWaitSeconds 30 | ConvertFrom-Json}
        finally{Pop-Location}
        if(!$reply.ok){throw $reply.error}
        $items=Get-Content "$scratch/archive.json" -Raw|ConvertFrom-Json -AsHashtable -NoEnumerate -DateKind String
    }else{
        # A standalone text scene needs the project root to resolve res://
        # and sibling Unity GUID references. Do not scan outside that root.
        if(!$InputItem.PSIsContainer -and $InputItem.Extension -in '.prefab','.unity','.mat','.tscn','.tres','.uasset','.umap'){
            $original=$InputItem
            $base=$InputItem.Directory
            while($base -and $base.Parent){
                if(($original.Extension -in '.tscn','.tres' -and [IO.File]::Exists("$($base.FullName)/project.godot")) -or
                   ($original.Extension -in '.prefab','.unity','.mat' -and $base.Name -ceq 'Assets') -or
                   ($original.Extension -in '.uasset','.umap' -and $base.Name -ceq 'Content')){
                    $InputItem=Assert-ArtPath $base.FullName
                    $rootFile=[IO.Path]::GetRelativePath($InputItem.FullName,$original.FullName).Replace('\','/')
                    break
                }
                $base=$base.Parent
            }
            if(!$rootFile -and $original.Extension -in '.prefab','.unity','.mat','.tscn','.tres'){
                $InputItem=Assert-ArtPath $original.DirectoryName;$rootFile=$original.Name
            }
        }
        $items=Get-ArtFiles $InputItem
    }
    foreach($f in $items){
        if($archive){
            $rel=$f.path;$ext=[IO.Path]::GetExtension($rel).TrimStart('.').ToLowerInvariant()
            $id=$f.id;$full="$scratch/$id.$ext";$bytes=$f.bytes
            if($ext -notin 'prefab','unity','mat','png','jpg','jpeg','glb','tga','wav','fbx','obj'){$skipCount++;continue}
        }else{
            $rel=if($InputItem.PSIsContainer){[IO.Path]::GetRelativePath($InputItem.FullName,$f.FullName).Replace('\','/')}else{$f.Name}
            $ext=$f.Extension.TrimStart('.').ToLowerInvariant()
            $full=$f.FullName;$bytes=$f.Length
            $id=if($InputItem.PSIsContainer){Get-ArtId $rel}else{'main'}
            if($ext -notin 'uasset','umap','png','jpg','jpeg','glb','tga','wav','fbx','obj','prefab','unity','mat','tscn','tres'){$skipCount++;continue}
            if([IO.File]::Exists("$full.meta")){
                $side=Assert-ArtPath "$full.meta"
                if($side.Length -le 2MB){
                    $stream=[IO.File]::OpenText($side.FullName)
                    try{
                        for($j=0;$j -lt 8 -and !$stream.EndOfStream;$j++){
                            if($stream.ReadLine() -cmatch '^guid:\s*([0-9a-fA-F]{32})\s*$'){
                                $id='u'+$Matches[1].ToLowerInvariant();break
                            }
                        }
                    }finally{$stream.Dispose()}
                }
            }
        }
        if(Test-BeEditorPath $rel){$skipCount++;continue}
        if($rel.Length -gt 1024 -or $rel -match '[\x00-\x1f]' -or $paths.Count -ge 65536){throw 'Art inventory limit'}
        if($ids.ContainsKey($id)){throw "Duplicate art GUID or ID: $rel"}
        $entry=@{path=$rel;ext=$ext;full=$full;id=$id;bytes=$bytes}
        $paths.Add($rel,$entry);$ids.Add($id,$entry)
    }
    if(!$paths.Count){throw 'No supported art inputs'}
    @{paths=$paths;ids=$ids;rootFile=$rootFile;skipped=$skipCount}
}

function Get-ArtReference([string]$Engine,[string]$Ref,$Sources){
    if($Engine -eq 'unity'){return $Sources.ids['u'+$Ref]}
    if($Engine -eq 'godot'){
        if(!$Ref.StartsWith('res://',[StringComparison]::Ordinal)){return}
        $path=$Ref.Substring(6)
    }else{
        if(!$Ref.StartsWith('/Game/',[StringComparison]::Ordinal)){return}
        $path=$Ref.Substring(6).Split('.')[0]+'.uasset'
    }
    if($path -match '(^|/)\.\.?(/|$)|[\\:]'){throw "Invalid resource reference: $Ref"}
    if($Sources.paths.ContainsKey($path)){return $Sources.paths[$path]}
}
function Get-ArtPlan($Sources,[string[]]$Selectors){
    $roots=[Collections.Generic.List[object]]::new()
    if($Selectors.Count){
        foreach($token in $Selectors){
            if($Sources.ids.ContainsKey($token)){$roots.Add($Sources.ids[$token])}
            elseif($Sources.paths.ContainsKey($token)){$roots.Add($Sources.paths[$token])}
            else{throw "Unknown art selection: $token"}
        }
    }elseif($Sources.rootFile){$roots.Add($Sources.paths[$Sources.rootFile])}
    else{foreach($e in $Sources.paths.Values){$roots.Add($e)}}
    $queue=[Collections.Generic.Queue[object]]::new()
    foreach($entry in $roots){$queue.Enqueue($entry)}
    $selected=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    while($queue.Count){
        $e=$queue.Dequeue()
        if(!$selected.Add($e.id)){continue}
        $refList=Add-ArtJob $e
        foreach($id in $refList){
            if($Sources.ids.ContainsKey($id) -and !$selected.Contains($id)){$queue.Enqueue($Sources.ids[$id])}
        }
    }
}
function Get-UeLinks($Pkg,$Sources) {
    $refs=@(foreach($i in $Pkg.objects.Keys){
        if($i -ge 0){continue}
        $obj=$Pkg.objects[$i]
        if($obj.type -in 'StaticMesh','SkeletalMesh','Texture2D','AnimSequence','Material','MaterialInstanceConstant','Skeleton','SoundWave'){
            $ref=Get-UeReference $Pkg $i
            if($ref.StartsWith('/Game/')){$ref}
        }
    })
    foreach($ref in ($refs | Sort-Object -Unique)){
        $target=Get-ArtReference 'unreal' $ref $Sources
        $id=if($target){$target.id}else{''}
        [ordered]@{ref=$ref;id=$id}
    }
}
function Convert-UeDocument($Pkg){
    $e=$Pkg.main
    $doc=[ordered]@{engine='unreal';class=$e.type;name=$e.name;units='cm';references=@()}
    switch($e.type){
        'World' {
            $doc.kind='scene';$doc.nodes=Get-UeScene $Pkg
            if(!$doc.nodes.Count){return}
        }
        {$_ -in 'Material','MaterialInstanceConstant'} {
            $doc.kind='material';$mat=Get-UeMaterial $Pkg;$doc.parameters=$mat.parameters;$doc.expressions=$mat.expressions
        }
        'AnimSequence' {
            $doc.kind='animation'
            $anim=Get-UeAnimation $Pkg (Get-UeFields $Pkg $e)
            $doc.tracks=$anim.tracks;$doc.frames=$anim.frames;$doc.seconds=$anim.seconds
        }
        {$_ -in 'Skeleton','SkeletalMesh'} {
            $doc.kind='skeleton';$null=Get-UeFields $Pkg $e
            $doc.bones=Get-UeBones $Pkg
        }
        default{return}
    }
    return $doc
}
function Convert-ArtDocument($Entry,$Sources,[byte[]]$Raw){
    $ext=$Entry.ext
    if($ext -in 'uasset','umap'){
        $p=Read-UePackage $Raw
        if(!$p){return}
        $ueLinks=@(Get-UeLinks $p $Sources)
        if($p.main.type -eq 'StaticMesh'){
            $data=Convert-UeMesh $p
            return @{data=$data;ext='glb';row=[ordered]@{kind='model/glb';class='StaticMesh';object=$p.main.name;ue4=$p.ue4;ue5=$p.ue5;dependencies=$ueLinks}}
        }
        $doc=Convert-UeDocument $p
        if(!$doc){return}
        if($p.main.type -eq 'SkeletalMesh'){
            $data=Convert-UeSkin $p $doc.bones
            return @{data=$data;ext='glb';row=[ordered]@{kind='model/glb';class='SkeletalMesh';object=$p.main.name;ue4=$p.ue4;ue5=$p.ue5;bones=$doc.bones.Count;dependencies=$ueLinks}}
        }
    }else{
        if($Raw.Length -gt 16MB){throw 'Text art document exceeds 16 MiB'}
        $text=[Text.UTF8Encoding]::new($false,$true).GetString($Raw).TrimStart([char]0xfeff)
        if($text.Contains([char]0)){throw 'Binary scene data unsupported'}
        if($ext -in 'prefab','unity','mat'){$doc=Get-UnityArt $text $ext}
        else{$doc=Get-GodotArt $text}
    }
    $links=[Collections.Generic.List[object]]::new()
    if($doc.engine -eq 'unreal'){foreach($link in $ueLinks){$links.Add($link)}}
    foreach($reference in $doc.references){
        $target=Get-ArtReference $doc.engine $reference $Sources
        $id=if($target){$target.id}else{''}
        $links.Add([ordered]@{ref=$reference;id=$id})
    }
    $doc.Remove('references')
    $doc.format='be.art/1';$doc.dependencies=$links
    $row=[ordered]@{kind=$doc.engine+'/'+$doc.kind;dependencies=$links}
    if($doc.engine -eq 'unreal'){$row.class=$doc.class;$row.object=$doc.name;$row.ue4=$p.ue4;$row.ue5=$p.ue5}
    foreach($k in 'nodes','tracks','bones','expressions'){if($doc.Contains($k)){$row[$k]=$doc[$k].Count}}
    $data=[Text.Encoding]::UTF8.GetBytes(($doc|ConvertTo-Json -Depth 32 -Compress))
    if($data.Length -gt 64MB){throw 'Asset document exceeds 64 MiB'}
    @{data=$data;ext='asset';row=$row}
}
