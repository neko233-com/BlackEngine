#requires -Version 7.7
# Public build-time values only. Selection is a named row, never a script
# or post-build hook. Revalidate the same schema on the receiving host.
function Assert-BuildVariant($row){
    if($row -isnot [Collections.IDictionary]){throw 'Invalid build variant'}
    foreach($field in $row.psbase.Keys){
        if($field -cnotin 'id','platform','brand','applicationId','appId','title','environment','channel','review','market','endpoint','icon','version','build'){
            throw "Unknown variant field $field"
        }
        if($field -ne 'build' -and $row[$field] -isnot [string]){throw "Invalid variant value $field"}
    }
    foreach($key in 'id','brand','environment','channel','market'){
        if($row[$key] -cnotmatch '\A[a-zA-Z0-9][a-zA-Z0-9_-]{0,47}\z'){throw "Invalid variant $key"}
    }
    if($row.id -ceq 'default' -or $row['platform'] -cnotin $targets -or
       $row['review'] -cnotin 'none','cn-license','government' -or
       $row['appId'] -cnotmatch '\A[a-zA-Z0-9][a-zA-Z0-9._-]{0,95}\z'){throw 'Invalid variant platform, review type or AppID'}
    if($row.review -ceq 'cn-license' -and $row.market -ine 'CN'){throw 'cn-license requires market CN'}
    if($row['icon'] -and ($row.icon -cnotmatch '^assets/[a-zA-Z0-9_./-]+\.svg$' -or !(Test-BuildFile $row.icon))){throw 'Invalid brand icon'}
    if($row['endpoint']){
        $uri=[uri]$row.endpoint
        if($row.endpoint -cnotmatch '\Ahttps://[a-zA-Z0-9.:-]+(?:/[a-zA-Z0-9._~/-]*)?\z' -or !$uri.Host -or
            $uri.UserInfo -or $uri.Query -or $uri.Fragment -or $row.endpoint.Length -gt 255){throw 'Expected public HTTPS endpoint without credentials'}
    }
    $meta=@{applicationId=$row['applicationId'];title=$row['title'];version=$row['version'] ?? '1.0.0';build=$row['build'] ?? 1}
    $null=& "$tools/player-identity.ps1" -Identity $meta
}
function Get-BuildVariants {
    $file="$root/Editor/build-variants.json"
    if(![IO.Path]::Exists($file)){return}
    $book=Read-Data $file 256KB|ConvertFrom-Json -AsHashtable -DateKind String
    if($book.format -cne 'be.build-variants/1' -or $book.variants -isnot [array] -or $book.variants.Count -gt 128){throw 'Invalid build variant catalog'}
    $seen=@{}
    foreach($row in $book.variants){
        Assert-BuildVariant $row
        if($seen.ContainsKey($row.id)){throw "Duplicate variant id $($row.id)"}
        $seen[$row.id]=$true
        $row
    }
}
function Select-BuildVariant($data){
    if(!$data['variant'] -or $data.variant -ceq 'default'){return}
    $row=Get-BuildVariants | Where-Object id -CEQ $data.variant
    if(!$row -or ($data['target'] -and $row.platform -cne $data.target)){throw 'Choose a variant for the selected platform'}
    return $row
}
function Get-VariantScope($variant){
    if(!$variant){return ''}
    $values=foreach($field in 'id','platform','brand','applicationId','appId','environment','channel','review','market'){
        $variant[$field]
    }
    Get-TextHash ($values -join '/')
}
function Set-SnapshotVariant($folder,$row,$base){
    if(!$row){return $base}
    Assert-BuildVariant $row
    $player=[ordered]@{format='be.player/1';applicationId=$row.applicationId;version=$row['version'] ?? $base.version;build=$row['build'] ?? $base.build}
    $settings=Get-Content "$folder/game.settings.json" -Raw|ConvertFrom-Json -AsHashtable
    $settings.title=$row.title
    [IO.File]::WriteAllText("$folder/game.settings.json",($settings|ConvertTo-Json -Compress))
    [IO.File]::WriteAllText("$folder/player.settings.json",($player|ConvertTo-Json -Compress))
    if($row['icon'] -and $row.icon -cne 'assets/icon.svg'){
        Assert-Physical "$folder/$($row.icon)" $false
        [IO.File]::Copy("$folder/$($row.icon)","$folder/assets/icon.svg",$true)
    }
    # This marker lives only in the disposable input tree. Stage-Game
    # generates the optional typed Wang module from validated public fields.
    [IO.File]::WriteAllText("$folder/build.variant.json",($row|ConvertTo-Json -Compress))
    return & "$tools/player-identity.ps1" -Project $folder -RequireGraph
}
function Get-VariantRevision {
    $file="$root/Editor/build-variants.json"
    if(![IO.Path]::Exists($file)){return 'new'}
    return Get-TextHash (Read-Data $file 256KB)
}
function Save-BuildVariant($inputRow){
    $variant=$inputRow.draft
    Assert-BuildVariant $variant
    $old=[string]$inputRow.original
    $folder="$root/Editor"
    [void][IO.Directory]::CreateDirectory($folder);Assert-Physical $folder $true
    if($variant['icon']){Assert-Physical "$root/$($variant.icon)" $false}
    $path="$folder/build-variants.json"
    $lock="$folder/.build-variants.lock"
    if([IO.Path]::Exists($lock)){Assert-Physical $lock $false}
    $guard=[IO.File]::Open($lock,'OpenOrCreate','ReadWrite','None')
    $temp="$path.$([guid]::NewGuid().ToString('N')).tmp"
    try{
        $rev=Get-VariantRevision
        if($rev -cne $inputRow.variantRevision){throw 'Variant catalog changed. Reload first.'}
        $rows=@(Get-BuildVariants)
        if($old){
            if($old -cne $variant.id){throw 'Copy the variant to assign a new ID'}
            $at=[Array]::FindIndex[object]($rows,[Predicate[object]]{param($item) $item.id -ceq $old})
            if($at -lt 0){throw 'Unknown build variant'}
            $rows[$at]=$variant
        }else{
            if($rows.Count -ge 128 -or ($rows|Where-Object id -EQ $variant.id)){throw 'Duplicate variant or catalog full'}
            $rows+=@($variant)
        }
        $text=[ordered]@{format='be.build-variants/1';variants=$rows}|ConvertTo-Json -Depth 6
        if([Text.Encoding]::UTF8.GetByteCount($text) -gt 256KB){throw 'Variant catalog too large'}
        [IO.File]::WriteAllText($temp,$text)
        [IO.File]::Move($temp,$path,($rev -ne 'new'))
        return @{variants=$rows;variantRevision=(Get-TextHash $text);selected=$variant.id}
    }finally{$guard.Dispose();[IO.File]::Delete($temp)}
}
