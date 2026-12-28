#requires -Version 7.7
# A complete manifest (including deletions) refers to immutable 32 KiB
# objects. Both endpoints check the same portable input policy.
function Test-BuildFile([string]$path){
    if(!$path -or $path.Length -gt 480 -or $path -match '[\x00-\x1f<>:"\\|?*]' -or
       $path -match '(^|/)([._]|$|(?:con|prn|aux|nul|com[1-9]|lpt[1-9])(?:\.|/|$))|[. ](/|$)' -or
       $path -match '(^|/)(editor|tests?|probes?|pm|dist|build|node_modules|credentials?|secrets?)(/|\.|$)' -or
       $path -match '(?:^|[/._-])(private[-_]?key|secrets?|credentials?|keystore|passwords?|tokens?|service[-_]?account|api[-_]?key)(?:[._-]|$)|\.test\.wang$'){return $false}
    if($path -cin 'blackengine.project.json','game.settings.json','player.settings.json','logger.settings.json',
       'game.modules.json','wang.toml','wang.lock','keyboard.settings.json','gamepad.settings.json','post.settings.json'){return $true}
    if($path -cmatch '^(src|packages|vendor)/'){return $path -match '\.(wang|json|toml|lock|wgsl|glsl|hlsl|metal)$'}
    return $path.StartsWith('assets/',[StringComparison]::Ordinal) -and
        $path -match '\.(scene|json|meta|yaml|yml|png|jpe?g|webp|bmp|tga|gif|svg|ktx2?|glb|gltf|obj|fbx|mtl|pmx|vmd|ogg|mp3|wav|mp4|atlas|bin|bytes|beaudio|bemesh|betex|canvas|material|prefab|ttf|otf|wgsl|glsl|hlsl|metal|csv|tsv|txt|xml|shader|anim|asset|beui)$'
}
function New-SnapshotGit([string]$folder,[string[]]$arguments){
    $p=[Diagnostics.ProcessStartInfo]::new('git')
    $p.WorkingDirectory=$folder;$p.UseShellExecute=$false
    $p.RedirectStandardOutput=$p.RedirectStandardError=$true
    $p.StandardOutputEncoding=[Text.UTF8Encoding]::new($false,$true)
    foreach($key in 'GIT_DIR','GIT_WORK_TREE','GIT_INDEX_FILE','GIT_OBJECT_DIRECTORY','GIT_ALTERNATE_OBJECT_DIRECTORIES'){
        [void]$p.Environment.Remove($key)
    }
    foreach($key in @($p.Environment.Keys)){
        if($key -like 'BLACKENGINE_*'){[void]$p.Environment.Remove($key)}
    }
    $p.Environment['GIT_TERMINAL_PROMPT']='0';$p.Environment['GIT_OPTIONAL_LOCKS']='0'
    $p.Environment['GIT_ALLOW_PROTOCOL']='https';$p.Environment['GIT_NO_LAZY_FETCH']='1'
    foreach($a in @('-c','core.fsmonitor=false','--no-replace-objects')+$arguments){$p.ArgumentList.Add($a)}
    return $p
}
function Invoke-SnapshotGit([string]$folder,[string[]]$arguments){
    $proc=[Diagnostics.Process]::Start((New-SnapshotGit $folder $arguments))
    $buffer=[IO.MemoryStream]::new()
    try{
        $err=$proc.StandardError.ReadToEndAsync()
        $copy=$proc.StandardOutput.BaseStream.CopyToAsync($buffer)
        if(!$proc.WaitForExit(90000)){$proc.Kill($true);throw 'Git snapshot timed out'}
        $copy.GetAwaiter().GetResult()|Out-Null
        if($proc.ExitCode){throw "Git $($arguments[0]) failed. Check the local branch, commit and repository."}
        return [Text.UTF8Encoding]::new($false,$true).GetString($buffer.ToArray()).TrimEnd("`n","`r")
    }finally{$proc.Dispose();$buffer.Dispose()}
}
function Read-GitBlob($proc,[string]$oid){
    # Read the exact blob, without smudge filters, checkout or text decoding.
    $proc.StandardInput.Write($oid+"`n");$proc.StandardInput.Flush()
    $pipe=$proc.StandardOutput.BaseStream
    $line=''
    while($line.Length -lt 128){
        $c=$pipe.ReadByte()
        if($c -eq 10){break}
        if($c -lt 0){throw 'Git object stream closed early'}
        $line+=[char]$c
    }
    if($line -cnotmatch "^$oid blob ([0-9]+)$" -or [long]$Matches[1] -gt 256MB){throw 'Missing or oversize Git blob'}
    $bytes=[byte[]]::new([int]$Matches[1])
    $pipe.ReadExactly($bytes,0,$bytes.Length)
    if($pipe.ReadByte() -ne 10){throw 'Invalid Git object boundary'}
    return ,$bytes
}
function Get-SourceOptions($data){
    $branch=[string]$data['branch'];$commit=[string]$data['commit']
    if($branch -and ($branch -cnotmatch '^[a-zA-Z0-9_][a-zA-Z0-9._/-]{0,199}$' -or $branch -match '\.\.|//|/\.|[./]$|\.lock(/|$)')){throw 'Invalid Git branch'}
    if($commit -and $commit -cnotmatch '^[0-9a-fA-F]{7,40}$|^[0-9a-fA-F]{64}$'){throw 'Invalid Git commit'}
    $edits=!($branch -or $commit)
    if($data.Contains('edits')){
        if($data.edits -isnot [bool]){throw 'Invalid working tree option'}
        $edits=$data.edits
    }
    [ordered]@{branch=$branch;commit=$commit;edits=$edits}
}
function Get-SnapshotTree([string]$folder,[string]$commit){
    $map=[Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
    $tree=Invoke-SnapshotGit $folder @('ls-tree','-rz',$commit,'--','.')
    foreach($line in $tree.Split([char]0,[StringSplitOptions]::RemoveEmptyEntries)){
        $parts=$line.Split([char]9,2);$path=$parts[1]
        if(!(Test-BuildFile $path)){continue}
        if($parts[0] -cnotmatch '^100(?:644|755) blob ([a-f0-9]{40,64})$'){throw "Unsupported Git entry: $path"}
        $map.Add($path,$Matches[1])
    }
    return $map
}
function Resolve-OriginBranch([string]$folder,[string]$branch){
    $url=Invoke-SnapshotGit $folder @('remote','get-url','origin')
    $uri=$null
    if(![uri]::TryCreate($url,[UriKind]::Absolute,[ref]$uri) -or $uri.Scheme -ne 'https' -or
       !$uri.Host -or $uri.UserInfo -or $uri.Query -or $uri.Fragment){
        throw 'origin/ branches require an HTTPS origin without embedded credentials'
    }
    $ref='refs/heads/'+$branch.Substring(7)
    $line=Invoke-SnapshotGit $folder @('ls-remote','--exit-code','--refs','origin',$ref)
    $pair=$line.Split([char]9)
    if($pair.Count -ne 2 -or $pair[0] -cnotmatch '^(?:[0-9a-f]{40}|[0-9a-f]{64})$' -or $pair[1] -cne $ref){
        throw 'Expected one remote branch tip'
    }
    # Fetch only the resolved object graph. Do not write FETCH_HEAD, update
    # tracking refs, recurse into submodules, or switch the working copy.
    $null=Invoke-SnapshotGit $folder @('fetch','--no-write-fetch-head','--no-auto-maintenance','--no-tags',
        '--no-recurse-submodules','--refmap=','origin',$pair[0])
    return $pair[0]
}
function Get-SourceTree([string]$folder,$options){
    $git=$false
    if(Get-Command git -CommandType Application -ErrorAction SilentlyContinue){
        try{$git=(Invoke-SnapshotGit $folder @('rev-parse','--is-inside-work-tree')) -ceq 'true'}catch{}
        if($git -and ![IO.Path]::Exists("$folder/.git")){
            $git=[bool](Invoke-SnapshotGit $folder @('ls-files','--cached','--','blackengine.project.json'))
        }
    }
    $files=[Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
    $commit='';$head='';$branch=$options.branch
    if(!$git){
        if([IO.Path]::Exists("$folder/.git")){throw 'Cannot inspect Git ignore rules. Check Git and the project checkout.'}
        if($branch -or $options.commit -or !$options.edits){throw 'Git source requires a local Git checkout'}
        $stack=[Collections.Generic.Stack[string]]::new();$stack.Push($folder)
        while($stack.Count){
            foreach($entry in Get-ChildItem -LiteralPath $stack.Pop() -Force){
                $path=[IO.Path]::GetRelativePath($folder,$entry.FullName).Replace('\','/')
                if($entry.PSIsContainer){
                    if($path -cnotmatch '^(assets|src|packages|vendor)(/|$)' -or $entry.Name -match '^(?:[._]|(?:editor|tests?|probes?|pm|dist|build|node_modules)$)'){continue}
                    if($entry.Attributes -band [IO.FileAttributes]::ReparsePoint){throw "Linked source directory: $path"}
                    $stack.Push($entry.FullName)
                }elseif(Test-BuildFile $path){$files.Add($path,'')}
            }
        }
    }else{
        try{$head=Invoke-SnapshotGit $folder @('rev-parse','--verify','HEAD^{commit}')}
        catch{if(!$options.edits -or $branch -or $options.commit){throw}}
        $tip=$head
        if($branch){
            $ref="refs/heads/$branch"
            if($branch.StartsWith('origin/')){$ref=Resolve-OriginBranch $folder $branch}
            $tip=Invoke-SnapshotGit $folder @('rev-parse','--verify',"$ref^{commit}")
        }
        $commit=$tip
        if($options.commit){
            $commit=Invoke-SnapshotGit $folder @('rev-parse','--verify',"$($options.commit)^{commit}")
            if(!$commit.StartsWith($options.commit,[StringComparison]::OrdinalIgnoreCase)){throw 'Commit hash mismatch'}
            if($branch){$null=Invoke-SnapshotGit $folder @('merge-base','--is-ancestor',$commit,$tip)}
        }
        if($options.edits -and $commit -ceq $head){
            $names=Invoke-SnapshotGit $folder @('ls-files','-z','--cached','--others','--exclude-standard','--','.')
            foreach($path in $names.Split([char]0)){
                if((Test-BuildFile $path) -and [IO.File]::Exists("$folder/$path")){$files[$path]=''}
            }
        }else{
            $files=Get-SnapshotTree $folder $commit
            if($options.edits){
                $original=Get-SnapshotTree $folder $head
                $dirty=Invoke-SnapshotGit $folder @('diff','--relative','--no-renames','--no-ext-diff','--no-textconv','--name-only','-z','HEAD','--','.')
                $extra=Invoke-SnapshotGit $folder @('ls-files','-z','--others','--exclude-standard','--','.')
                foreach($path in ($dirty+$extra).Split([char]0)){
                    if(!(Test-BuildFile $path)){continue}
                    if($files[$path] -cne $original[$path]){throw "Local change conflicts with selected Git revision: $path"}
                    if([IO.File]::Exists("$folder/$path")){$files[$path]=''}else{[void]$files.Remove($path)}
                }
            }
        }
    }
    if(!$options.edits){$head=''}
    return @{files=$files;commit=$commit;head=$head}
}
function Add-SnapshotChunks([byte[]]$bytes,[string]$store){
    $digest=[Security.Cryptography.SHA256]::Create()
    try {
    for($i=0;$i -lt $bytes.Length;$i+=32768){
        $n=[Math]::Min(32768,$bytes.Length-$i)
        $hash=[Convert]::ToHexStringLower($digest.ComputeHash($bytes,$i,$n))
        $file="$store/$hash"
        if(![IO.File]::Exists($file)){
            $stream=[IO.File]::Open($file,'CreateNew','Write','None')
            try{$stream.Write($bytes,$i,$n)}finally{$stream.Dispose()}
        }
        $hash
    }
    }finally{$digest.Dispose()}
}
function New-BuildSnapshot([string]$folder,[string]$store,$selection,$variant,[string]$ExpectedApp){
    $tree=Get-SourceTree $folder $selection
    $rows=[Collections.Generic.List[object]]::new()
    $names=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $total=0L
    $paths=[string[]]@($tree.files.Keys);[Array]::Sort($paths,[StringComparer]::Ordinal)
    $batch=$null
    try{
    foreach($path in $paths){
        if(!$names.Add($path)){throw "Case collision: $path"}
        $oid=$tree.files[$path]
        if($oid){
            if(!$batch){
                $start=New-SnapshotGit $folder @('cat-file','--batch')
                $start.RedirectStandardInput=$true
                $start.StandardInputEncoding=[Text.UTF8Encoding]::new($false)
                $batch=[Diagnostics.Process]::Start($start)
                $errors=$batch.StandardError.ReadToEndAsync()
            }
            $bytes=Read-GitBlob $batch $oid
        }
        else{
            $file="$folder/$path";Assert-Physical $file $false
            if([IO.FileInfo]::new($file).Length -gt 256MB){throw "File exceeds 256 MiB: $path"}
            $bytes=[IO.File]::ReadAllBytes($file)
        }
        $total+=$bytes.Length
        if($total -gt 1GB -or $rows.Count -ge 32768 -or $bytes.Length -gt 256MB){throw 'Snapshot exceeds project limits'}
        if($path -match '\.(json|toml|wang|txt|yaml|yml|xml|lock|csv|tsv)$'){
            $text=[Text.Encoding]::UTF8.GetString($bytes)
            if($text -match '-----BEGIN [A-Z ]*PRIVATE KEY-----|(?i)"(?:private_key|client_secret|access_token|password|api_key)"\s*:\s*"[^"]+"|https?://[^/\s"]+:[^/\s"]+@'){throw "Possible credential in $path"}
        }
        if($bytes.Length -lt 1024 -and [Text.Encoding]::ASCII.GetString($bytes).StartsWith('version https://git-lfs.github.com/spec/')){throw "Unresolved Git LFS pointer: $path"}
        if($ExpectedApp -and $path -ceq 'player.settings.json'){
            $meta=[Text.Encoding]::UTF8.GetString($bytes).TrimStart([char]0xfeff)|ConvertFrom-Json -AsHashtable
            if($meta.applicationId -cne $ExpectedApp){throw 'Selected revision belongs to a different project'}
        }
        $rows.Add([ordered]@{path=$path;size=$bytes.Length;chunks=@(Add-SnapshotChunks $bytes $store)})
    }
    }finally{
        if($batch){
            $batch.StandardInput.Close()
            if(!$batch.WaitForExit(5000)){$batch.Kill($true)}
            $batch.Dispose()
        }
    }
    foreach($name in 'player.settings.json','blackengine.project.json','game.settings.json','assets/game.graph.json'){
        if(!$names.Contains($name)){throw "Missing snapshot input: $name"}
    }
    $manifest=[ordered]@{format='be.source/1';branch=$selection.branch;commit=$tree.commit;head=$tree.head;edits=$selection.edits;variant=$variant;files=$rows}
    $json=[Text.Encoding]::UTF8.GetBytes(($manifest|ConvertTo-Json -Depth 9 -Compress))
    $parts=@(Add-SnapshotChunks $json $store)
    $index=[Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject $parts -Compress))
    if($index.Length -gt 32768){throw 'Snapshot index too large'}
    $hash=Add-SnapshotChunks $index $store
    return @{id=$hash;bytes=$total;count=$rows.Count;commit=$tree.commit;edits=$selection.edits}
}
function Read-SnapshotChunk([string]$store,[string]$hash){
    if($hash -cnotmatch '\A[a-f0-9]{64}\z'){throw 'Invalid snapshot digest'}
    $file="$store/$hash";Assert-Physical $file $false
    if([IO.FileInfo]::new($file).Length -gt 32768){throw 'Oversized snapshot chunk'}
    $data=[IO.File]::ReadAllBytes($file)
    if([Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($data)) -cne $hash){throw "Damaged snapshot chunk: $hash"}
    return ,$data
}
function Restore-BuildSnapshot([string]$store,[string]$hash,[string]$destination){
    $parts=[Text.Encoding]::UTF8.GetString((Read-SnapshotChunk $store $hash))|ConvertFrom-Json -NoEnumerate
    if($parts -isnot [array] -or $parts.Count -gt 490){throw 'Invalid snapshot index'}
    $stream=[IO.MemoryStream]::new()
    try{
        foreach($part in $parts){$data=Read-SnapshotChunk $store $part;$stream.Write($data)}
        $manifest=[Text.UTF8Encoding]::new($false,$true).GetString($stream.ToArray()) | ConvertFrom-Json -AsHashtable -DateKind String -Depth 12
    }finally{$stream.Dispose()}
    if($manifest.format -cne 'be.source/1' -or $manifest.files -isnot [array] -or $manifest.files.Count -gt 32768){throw 'Invalid source manifest'}
    if([IO.Path]::Exists($destination)){throw 'Snapshot needs a fresh destination'}
    [void][IO.Directory]::CreateDirectory($destination)
    $total=0L;$names=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach($row in $manifest.files){
        $path=$row.path
        if($path -isnot [string] -or !(Test-BuildFile $path) -or !$names.Add($path) -or
           $row.size -lt 0 -or $row.size -gt 256MB -or $row.chunks -isnot [array] -or
           $row.chunks.Count -ne [Math]::Ceiling($row.size/32768.0)){throw 'Invalid snapshot file entry'}
        $total+=$row.size;if($total -gt 1GB){throw 'Snapshot exceeds 1 GiB'}
        $file=Join-Path $destination $path
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($file))
        $out=[IO.File]::Open($file,'CreateNew','Write','None')
        try{
            foreach($id in $row.chunks){
                $data=Read-SnapshotChunk $store $id
                if($data.Length -ne [Math]::Min(32768L,$row.size-$out.Position)){throw 'Wrong chunk length'}
                $out.Write($data)
            }
        }finally{$out.Dispose()}
    }
    return $manifest
}
