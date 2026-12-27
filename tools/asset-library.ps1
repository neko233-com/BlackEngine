#requires -Version 7.5
# Read only data from a Wang checkout. Never invoke package code or a build hook.
param(
    [Parameter(Mandatory)][ValidateSet('list','verify','import')][string]$Action,
    [Parameter(Mandatory)][string]$Package,
    [string]$Group,
    [string]$Project,
    [string]$ExpectedIndexSha256,
    [string]$ArtObjectRoot,
    [switch]$MergeArt,
    [switch]$RequireGuid
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$checkIndex=$PSBoundParameters.ContainsKey('ExpectedIndexSha256')
if($checkIndex){
    if($Action -ne 'import'){throw 'ExpectedIndexSha256 is only valid for import'}
    if($ExpectedIndexSha256 -cnotmatch '\A[0-9a-f]{64}\z'){throw 'ExpectedIndexSha256 must be 64 lowercase hexadecimal characters'}
}

function Assert-LibraryId($Value) {
    if($Value -isnot [string] -or $Value -cnotmatch '\A[a-z][a-z0-9_-]{0,63}\z' -or
       $Value -match '\A(con|prn|aux|nul|com[0-9]|lpt[0-9])\z'){throw "Invalid library identifier: $Value"}
}
function Get-LibraryEntry([string]$Path,[switch]$Directory,[switch]$Create) {
    if($Create -and $Directory -and ![IO.Path]::Exists($Path)){[void][IO.Directory]::CreateDirectory($Path)}
    $item=Get-Item -LiteralPath $Path -Force
    if($item.PSIsContainer -ne $Directory.IsPresent -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)){
        throw "Unexpected file type or link: $Path"
    }
    $item
}
function Read-LibraryText([string]$Path,[int]$Limit){
    $item=Get-LibraryEntry $Path
    if($item.Length -gt $Limit){throw "Metadata too large: $Path"}
    [IO.File]::ReadAllText($item.FullName,[Text.UTF8Encoding]::new($false,$true))
}
function Read-LibraryJson([string]$Path,[int]$Limit) {
    $text=Read-LibraryText $Path $Limit
    $doc=[Text.Json.JsonDocument]::Parse($text)
    try {
        $pending=[Collections.Generic.Stack[Text.Json.JsonElement]]::new()
        $pending.Push($doc.RootElement)
        while($pending.Count){
            $entry=$pending.Pop()
            if($entry.ValueKind -eq 'Object'){
                $keys=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
                foreach($field in $entry.EnumerateObject()){
                    if(!$keys.Add($field.Name)){throw "Duplicate field in $Path"}
                    $pending.Push($field.Value)
                }
            }elseif($entry.ValueKind -eq 'Array'){
                foreach($element in $entry.EnumerateArray()){$pending.Push($element)}
            }
        }
    } finally {$doc.Dispose()}
    ConvertFrom-Json -InputObject $text -AsHashtable -DateKind String -Depth 8 -NoEnumerate
}
function Get-LibraryField([string]$Text,[string]$Key){
    $fields=[regex]::Matches($Text,'(?m)^\s*'+$Key+'\s*=\s*"([^"]+)"[ \t]*(?:#[^\r\n]*)?\r?$')
    if($fields.Count -ne 1){throw "Expected a single quoted package $Key"}
    $fields[0].Groups[1].Value
}
function Get-LibraryFile([string]$Root,$File) {
    if($File -isnot [string] -or $File.Length -gt 512){throw 'Invalid asset file'}
    $parts=$File.Split('/')
    if($parts.Count -gt 24){throw 'Too many asset directories'}
    $at=$Root
    for($i=0;$i -lt $parts.Count;$i++){
        $leaf=$parts[$i]
        if($leaf -cnotmatch '\A[\p{L}\p{Nd}_-][\p{L}\p{Nd}_. -]{0,126}(?<![. ])\z' -or
           $leaf -match '^(con|prn|aux|nul|com[0-9]|lpt[0-9])(\.|$)'){throw "Invalid asset path: $File"}
        $at=(Get-LibraryEntry "$at/$leaf" -Directory:($i -lt $parts.Count-1)).FullName
    }
    $at
}
function Get-LibraryHash([string]$File){
    (Get-FileHash -LiteralPath $File -Algorithm SHA256).Hash.ToLowerInvariant()
}
. "$PSScriptRoot/asset-guid-map.ps1"
. "$PSScriptRoot/player-boundary.ps1"
$script:libraryGuidMap=$null
function Read-LibraryGuidMap([string]$Assets){
    $map=[Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
    $stack=[Collections.Generic.Stack[string]]::new()
    $stack.Push($Assets)
    $count=0
    while($stack.Count){
        $dir=$stack.Pop()
        foreach($entry in Get-ChildItem -LiteralPath $dir -Force){
            if($entry.Name.EndsWith('~',[StringComparison]::Ordinal)){continue}
            if($entry.Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Linked asset metadata path'}
            $rel=[IO.Path]::GetRelativePath($Assets,$entry.FullName).Replace('\','/')
            if ($rel.Length -gt 4089 -or $entry.Name.Length -gt 255) { throw 'Asset metadata path too long' } # assets/ + relative <= 4096 UTF-16 units
            if($entry.PSIsContainer){
                $stack.Push($entry.FullName);continue
            }
            if(!$entry.Name.EndsWith('.meta',[StringComparison]::Ordinal)){continue}
            $count++
            if($count -gt 65536){throw 'Too many asset metadata files'}
            if ($entry.Length -gt 1024) {throw "Invalid asset metadata: $rel"}
            $guid=(ConvertFrom-BeAssetMeta ([IO.File]::ReadAllText($entry.FullName,[Text.UTF8Encoding]::new($false,$true))) $rel).guid
            if($map.ContainsKey($guid)){throw "Duplicate asset GUID: $guid"}
            if($rel.Length -le 5){throw "Invalid asset metadata: $rel"}
            $map.Add($guid,$rel.Substring(0,$rel.Length-5))
        }
    }
    return $map
}
function Resolve-LibraryAssetFile([string]$Assets,[string]$File){
    if($File.StartsWith('guid:',[StringComparison]::Ordinal)){
        $guid=$File.Substring(5)
        if($guid -cnotmatch '\A[0-9a-f]{12}4[0-9a-f]{3}[89ab][0-9a-f]{15}\z'){throw "Invalid asset GUID reference: $File"}
        if($null -eq $script:libraryGuidMap){$script:libraryGuidMap=Read-LibraryGuidMap $Assets}
        if(!$script:libraryGuidMap.ContainsKey($guid)){throw "Unknown asset GUID: $guid"}
        return $script:libraryGuidMap[$guid]
    }
    return $File
}
$root=(Get-LibraryEntry $Package -Directory).FullName
$toml=Read-LibraryText "$root/wang.toml" 1MB
$section=[regex]::Match($toml,'(?ms)^\s*\[package\]\s*(.*?)(?=^\s*\[|\z)')
if(!$section.Success){throw 'Missing Wang package'}
$name=Get-LibraryField $section.Groups[1].Value 'name'
Assert-LibraryId $name
$version=Get-LibraryField $section.Groups[1].Value 'version'
if($version -cnotmatch '\A[0-9]+\.[0-9]+\.[0-9]+(?:-[A-Za-z0-9.-]+)?\z'){throw 'Invalid Wang package version'}
$meta=Read-LibraryJson "$root/wang.assets.json" 4MB
if($meta -isnot [Collections.IDictionary] -or $meta.Count -ne 2 -or $meta['format'] -cne 'wang.assets/1' -or
   $meta['groups'] -isnot [array] -or !$meta.groups.Count){throw 'Expected wang.assets/1 and a group directory'}
$names=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
foreach($id in $meta.groups){
    Assert-LibraryId $id
    if(!$names.Add($id)){throw "Duplicate group: $id"}
}
if($Action -eq 'list'){
    [ordered]@{name=$name;version=$version;groups=$meta.groups}|ConvertTo-Json -Compress
    return
}
if(!$names.Contains($Group)){throw "Unknown group: $Group"}
$assets=(Get-LibraryEntry "$root/assets" -Directory).FullName
$rows=Read-LibraryJson "$assets/$Group.catalog.json" 16MB
if($ArtObjectRoot){
    if($Group -cne 'art' -or $RequireGuid){throw 'An art cache requires the content-addressed art group'}
    $assets=(Get-LibraryEntry $ArtObjectRoot -Directory).FullName
}
if($rows -isnot [array] -or !$rows.Count -or $rows.Count -gt 65536){throw 'Expected 1..65536 assets per group'}
$entries=[Collections.Generic.SortedDictionary[string,string]]::new([StringComparer]::Ordinal)
$objects=[Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
$sources=[Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
$types='png','jpg','jpeg','webp','bmp','ogg','wav','flac','mp3','glb','betex','asset'
[long]$bytes=0
foreach($row in $rows){
    if($row -isnot [Collections.IDictionary] -or $row.Count -ne 3 -or $row['sha256'] -isnot [string] -or
       $row.sha256 -cnotmatch '\A[0-9a-f]{64}\z' -or $row['file'] -isnot [string]){throw 'Invalid asset entry'}
    Assert-LibraryId $row['id']
    if($RequireGuid -and !$row.file.StartsWith('guid:',[StringComparison]::Ordinal)){
        throw "Missing GUID reference: $($row.id)"
    }
    $resolved=Resolve-LibraryAssetFile $assets $row.file
    $ext=[IO.Path]::GetExtension($resolved).TrimStart('.').ToLowerInvariant()
    if($ArtObjectRoot -and $resolved -cne "$($row.sha256.Substring(0,2))/$($row.sha256).$ext"){
        throw 'Invalid cached art object path'
    }
    # Resolve GUIDs and validate path components before filtering. This keeps
    # a renamed object from smuggling reference bytes into a runtime index.
    if(Test-BeEditorPath "assets/$resolved"){
        $null=Get-LibraryFile $assets $resolved
        continue
    }
    if($ext -cnotin $types){throw "Unsupported asset type: $ext"}
    if(!$sources.ContainsKey($resolved)){
        $source=Get-LibraryFile $assets $resolved
        $hash=Get-LibraryHash $source
        $sources.Add($resolved,$hash)
        $key="$hash.$ext"
        if(!$objects.ContainsKey($key)){
            $objects.Add($key,$source)
            $bytes+=([IO.FileInfo]$source).Length
        }
    }
    if($sources[$resolved] -cne $row.sha256){throw "Asset hash mismatch: $($row.id)"}
    if($entries.ContainsKey($row.id)){throw "Duplicate asset ID: $($row.id)"}
    $entries.Add($row.id,"$($row.sha256).$ext")
}
$result=[ordered]@{name=$name;version=$version;group=$Group;entries=$entries.Count;objects=$objects.Count;bytes=$bytes;copied=0;reused=0}
if($Action -eq 'verify'){$result|ConvertTo-Json -Compress;return}
if(!$Project){throw 'Specify a project directory'}
$projectRoot=(Get-LibraryEntry $Project -Directory).FullName
$manifest=Read-LibraryJson "$projectRoot/blackengine.project.json" 16KB
if($manifest -isnot [Collections.IDictionary] -or $manifest['format'] -cne 'blackengine.project/1'){throw 'Invalid BlackEngine project'}
$dir=(Get-LibraryEntry "$projectRoot/assets" -Directory).FullName
foreach($part in 'libraries',$name){$dir=(Get-LibraryEntry "$dir/$part" -Directory -Create).FullName}
$store=(Get-LibraryEntry "$dir/objects" -Directory -Create).FullName
# Keep a writer lease per package. Readers can continue using the old index.
$leasePath="$dir/.import.lock"
$lease=[IO.FileStream]::new($leasePath,'CreateNew','ReadWrite','None',4096,[IO.FileOptions]::DeleteOnClose)
try {
    $index="$dir/$Group.tsv"
    $prefix="WAL1`t$name`t$Group`t"
    $old=$null
    if([IO.Path]::Exists($index)){
        $old=Read-LibraryText $index 16MB
        if(!$old.StartsWith($prefix,[StringComparison]::Ordinal)){throw "Refusing to replace unrelated index: $index"}
        if($MergeArt){
            if($Group -cne 'art'){throw 'Incremental selection requires an art group'}
            $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
            foreach($line in ($old.Split("`n")|Select-Object -Skip 1)){
                if(!$line){continue}
                $fields=$line.Split("`t")
                if($fields.Count -ne 2 -or !$seen.Add($fields[0]) -or $fields[1] -cnotmatch '\A[0-9a-f]{64}\.[a-z0-9]{3,5}\z'){throw 'Invalid existing art index'}
                Assert-LibraryId $fields[0]
                if(!$entries.ContainsKey($fields[0])){
                    $file=Get-LibraryFile $store "$($fields[1].Substring(0,2))/$($fields[1])"
                    if((Get-LibraryHash $file) -cne $fields[1].Substring(0,64)){throw 'Corrupt retained art object'}
                    $entries.Add($fields[0],$fields[1])
                }
            }
            if($entries.Count -gt 65536){throw 'Too many objects in merged group'}
            $result.entries=$entries.Count
        }
    }
    $data=[Text.StringBuilder]::new()
    [void]$data.Append("$prefix$version`n")
    foreach($entry in $entries.GetEnumerator()){[void]$data.Append("$($entry.Key)`t$($entry.Value)`n")}
    if($checkIndex){
        # Match the BOM-free UTF-8 bytes written by File.WriteAllText below.
        $digest=[Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($data.ToString())))
        if($digest -cne $ExpectedIndexSha256){throw "WAL1 index SHA-256 mismatch for $name/$Group, expected $ExpectedIndexSha256, got $digest"}
    }
    foreach($pair in $objects.GetEnumerator()){
        $key=$pair.Key
        $hash=$key.Substring(0,64)
        $bucket=(Get-LibraryEntry "$store/$($key.Substring(0,2))" -Directory -Create).FullName
        $dest="$bucket/$key"
        if([IO.Path]::Exists($dest)){
            $null=Get-LibraryEntry $dest
            if((Get-LibraryHash $dest) -cne $hash){throw "Modified library object: $key"}
            $result.reused++
            continue
        }
        $tmp="$bucket/$([guid]::NewGuid().ToString('N')).partial"
        try {
            [IO.File]::Copy($pair.Value,$tmp,$false)
            if((Get-LibraryHash $tmp) -cne $hash){throw 'Asset changed while copying'}
            [IO.File]::Move($tmp,$dest,$false)
            $result.copied++
        } finally {if([IO.File]::Exists($tmp)){[IO.File]::Delete($tmp)}}
    }
    $result.index="assets/libraries/$name/$Group.tsv"
    $result.changed=$old -cne $data.ToString()
    if($result.changed){
        $tempIndex="$dir/$([guid]::NewGuid().ToString('N')).partial"
        try {
            [IO.File]::WriteAllText($tempIndex,$data.ToString())
            [IO.File]::Move($tempIndex,$index,$null -ne $old)
        } finally {if([IO.File]::Exists($tempIndex)){[IO.File]::Delete($tempIndex)}}
    }
} finally {$lease.Dispose()}
$result | ConvertTo-Json -Compress
