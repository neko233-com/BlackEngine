#requires -Version 7.5
# Parse the authoring DAG, never evaluate it. Used by both baking and signing.
using namespace System.Collections.Generic
param(
    [Parameter(Mandatory)][string]$Graph,
    [string]$AssetGroup,
    [switch]$Inspect,
    [string]$Impact
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/player-boundary.ps1"
function Require-Id($Id) {
    if ($Id -isnot [string] -or $Id -cnotmatch '\A[a-z][a-z0-9_-]{0,31}\z') { throw "Invalid graph ID: $Id" }
}
function Ordered-Ids($Values) {
    [string[]]$names = @($Values)
    [array]::Sort($names,[StringComparer]::Ordinal)
    return $names
}
# ConvertFrom-Json alone would silently keep the last occurrence of a key.
function Check-Keys([Text.Json.JsonElement]$Value) {
    if ($Value.ValueKind -eq 'Object') {
        $keys = [HashSet[string]]::new([StringComparer]::Ordinal)
        foreach ($prop in $Value.EnumerateObject()) {
            if (!$keys.Add($prop.Name)) { throw "Duplicate graph property $($prop.Name)" }
            Check-Keys $prop.Value
        }
    } elseif ($Value.ValueKind -eq 'Array') {
        foreach ($child in $Value.EnumerateArray()) { Check-Keys $child }
    }
}
function Source-File([string]$Base, [string]$Name, [string]$Type) {
    $path = $Base
    foreach ($component in $Name.Split('/')) {
        if ($component -cnotmatch '\A[\p{L}\p{N}_-][\p{L}\p{N}_. -]*\z' -or $component -match '[. ]\z' -or
            $component -match '\A(con|prn|aux|nul|com[1-9]|lpt[1-9])(\.|\z)') { throw "Invalid asset path: $Name" }
        $path = [IO.Path]::Combine($path,$component)
        if ([IO.File]::GetAttributes($path) -band [IO.FileAttributes]::ReparsePoint) { throw "Asset link: $Name" }
    }
    $src = [IO.FileInfo]::new($path)
    Assert-BePlayerInput $path
    if (!$src.Exists -or $src.Extension -notin $extensions[$Type] -or $src.Length -gt $bounds[$Type]) {
        throw "Invalid $Type source: $Name"
    }
    return $src.FullName
}
$script:guidBase = $null
$script:guidMap = $null
function Resolve-GuidAsset([string]$Base, [string]$Guid) {
    if ($null -eq $script:guidMap -or $script:guidBase -cne $Base) {
        $map = [Dictionary[string,string]]::new([StringComparer]::Ordinal)
        $stack = [Stack[string]]::new()
        $stack.Push($Base)
        $count = 0
        $opts = [Text.Json.JsonDocumentOptions]::new()
        $opts.MaxDepth = 4
        while ($stack.Count) {
            $dir = $stack.Pop()
            foreach ($entry in Get-ChildItem -LiteralPath $dir -Force) {
                if ($entry.Name.EndsWith("~",[StringComparison]::Ordinal)) { continue }
                if ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Asset link' }
                $rel = [IO.Path]::GetRelativePath($Base,$entry.FullName).Replace('\','/')
                if ($entry.PSIsContainer) {
                    if ($rel.Length -gt 200) { throw 'Asset metadata path too deep' }
                    $stack.Push($entry.FullName)
                    continue
                }
                if ($rel.Length -gt 240) { throw 'Asset metadata path too long' }
                if (!$entry.Name.EndsWith('.meta',[StringComparison]::Ordinal)) { continue }
                $count++
                if ($count -gt 65536) { throw 'Too many asset metadata files' }
                if ($entry.Length -gt 1024) { throw "Invalid asset metadata: $rel" }
                $body = [IO.File]::ReadAllText($entry.FullName,[Text.UTF8Encoding]::new($false,$true))
                $metaDoc = $null
                try {
                    $metaDoc = [Text.Json.JsonDocument]::Parse($body,$opts)
                    if ($metaDoc.RootElement.ValueKind -ne [Text.Json.JsonValueKind]::Object) { throw 'Expected object' }
                    $keys = [HashSet[string]]::new([StringComparer]::Ordinal)
                    $fmt = $null; $g = $null
                    foreach ($p in $metaDoc.RootElement.EnumerateObject()) {
                        if (!$keys.Add($p.Name)) { throw "Duplicate metadata property: $($p.Name)" }
                        if ($p.Name -ceq 'format' -and $p.Value.ValueKind -eq [Text.Json.JsonValueKind]::String) { $fmt = $p.Value.GetString() }
                        elseif ($p.Name -ceq 'guid' -and $p.Value.ValueKind -eq [Text.Json.JsonValueKind]::String) { $g = $p.Value.GetString() }
                        else { throw "Unexpected metadata property: $($p.Name)" }
                    }
                    if ($keys.Count -ne 2 -or $fmt -cne 'be.asset/1' -or $g -isnot [string] -or
                        $g -cnotmatch '\A[0-9a-f]{12}4[0-9a-f]{3}[89ab][0-9a-f]{15}\z') { throw 'Invalid metadata format or GUID' }
                } catch {
                    throw "Invalid asset metadata \${rel}: $($_.Exception.Message)"
                } finally { if ($metaDoc) { $metaDoc.Dispose() } }
                if ($map.ContainsKey($g)) { throw "Duplicate asset GUID \${g}: $($map[$g]) and $rel" }
                $owner = $rel.Substring(0,$rel.Length-5)
                if (!$owner) { throw "Invalid asset metadata: $rel" }
                $map.Add($g,$owner)
            }
        }
        $script:guidBase = $Base
        $script:guidMap = $map
    }
    if (!$script:guidMap.ContainsKey($Guid)) { throw "Unknown asset GUID: $Guid" }
    return $script:guidMap[$Guid]
}
$file = Get-Item -LiteralPath $Graph -Force
if ($file.PSIsContainer -or $file.Length -gt 262144 -or $file.Attributes -band [IO.FileAttributes]::ReparsePoint) {
    throw 'Expected a regular asset graph up to 256 KiB'
}
Assert-BePlayerInput $file.FullName
$text = [IO.File]::ReadAllText($file.FullName,[Text.UTF8Encoding]::new($false,$true))
$options = [Text.Json.JsonDocumentOptions]::new()
$options.MaxDepth = 6
$json = [Text.Json.JsonDocument]::Parse($text,$options)
try { Check-Keys $json.RootElement } finally { $json.Dispose() }
$doc = ConvertFrom-Json -InputObject $text -AsHashtable -Depth 6 -DateKind String -NoEnumerate
if ($doc -isnot [Collections.IDictionary] -or $doc.psbase.Count -ne 4 -or
    $doc['format'] -isnot [string] -or $doc['format'] -cne 'blackengine.graph/1' -or
    $doc['assets'] -isnot [Collections.IDictionary] -or $doc['packages'] -isnot [Collections.IDictionary]) {
    throw 'Expected blackengine.graph/1 with default, assets and packages'
}
Require-Id $doc['default']
if (!$AssetGroup) { $AssetGroup = $doc['default'] }
Require-Id $AssetGroup
$assets = $doc['assets']
$groups = $doc['packages']
if ($assets.psbase.Count + $groups.psbase.Count -gt 512) { throw 'Graph exceeds 512 nodes' }
$extensions = @{scene=@('.json','.scene');texture=@('.json','.png');audio=@('.json','.wav')}
$bounds = @{scene=8388608;texture=33554432;audio=2097152}
$kinds = @{rgb='BE1';scene='BE2';texture='BE3';audio='BE5'}
$leaves = [ordered]@{}
$closures = @{}
foreach ($id in (Ordered-Ids $assets.psbase.Keys)) {
    Require-Id $id
    $node = $assets[$id]
    if ($node -isnot [Collections.IDictionary] -or $node.psbase.Count -ne 1) { throw "Expected one asset source: $id" }
    $type = @($node.psbase.Keys)[0]
    $value = $node[$type]
    if ($type -cnotin $kinds.Keys -or $value -isnot [string]) { throw "Unknown asset source: $id" }
    if ($type -ceq 'rgb') {
        if ($value -cnotmatch '\A[0-9a-fA-F]{6}\z') { throw "Invalid tint: $id" }
        $source = $value.ToUpperInvariant()
    } elseif ($value -cmatch '\Aguid:([0-9a-f]{12}4[0-9a-f]{3}[89ab][0-9a-f]{15})\z') {
        $guidName = $Matches[1]
        $resolved = Resolve-GuidAsset $file.DirectoryName $guidName
        $source = Source-File $file.DirectoryName $resolved $type
    } elseif ($value.StartsWith('guid:', [StringComparison]::Ordinal)) {
        throw "Invalid GUID source: $id"
    } else {
        $source = Source-File $file.DirectoryName $value $type
    }
    $leaves[$id] = @{Type=$type;Kind=$kinds[$type];Value=$source}
    $closures[$id] = @{$type=$id}
}
# Topological pass: queue IDs in ordinal order, merge at most four slots per edge.
$pending = @{}
$users = @{}
$ready = [SortedSet[string]]::new([StringComparer]::Ordinal)
foreach ($id in $groups.psbase.Keys) {
    Require-Id $id
    $refs = $groups[$id]
    if ($assets.Contains($id) -or $refs -isnot [array] -or $refs.Length -notin 1..32) { throw "Invalid package: $id" }
    $pending[$id] = 0
    $seen = [HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($ref in $refs) {
        Require-Id $ref
        if (!$seen.Add($ref)) { throw "Repeated edge: $id -> $ref" }
        if ($assets.Contains($ref)) { continue }
        if (!$groups.Contains($ref)) { throw "Missing dependency: $id -> $ref" }
        if (!$users.ContainsKey($ref)) { $users[$ref] = [List[string]]::new() }
        $users[$ref].Add($id)
        $pending[$id]++
    }
    if (!$pending[$id]) { [void]$ready.Add($id) }
}
$order = [ordered]@{}
while ($ready.Count) {
    $id = $ready.Min
    [void]$ready.Remove($id)
    $closure = @{}
    $order[$id] = @(Ordered-Ids $groups[$id])
    foreach ($ref in $order[$id]) {
        foreach ($slot in $closures[$ref].GetEnumerator()) {
            if ($closure.ContainsKey($slot.Key) -and $closure[$slot.Key] -cne $slot.Value) {
                throw "Conflicting $($slot.Key) assets in $id"
            }
            $closure[$slot.Key] = $slot.Value
        }
    }
    $closures[$id] = $closure
    foreach ($user in $users[$id]) {
        $pending[$user]--
        if (!$pending[$user]) { [void]$ready.Add($user) }
    }
}
if ($order.psbase.Count -ne $groups.psbase.Count) { throw 'Cyclic asset graph' }
foreach ($name in $doc['default'],$AssetGroup) {
    if (!$groups.Contains($name) -or !$closures[$name]['rgb'] -or !$closures[$name]['scene'] -or !$closures[$name]['texture']) {
        throw "Missing or incomplete asset group: $name"
    }
}
if ($PSBoundParameters.ContainsKey('Impact')) {
    Require-Id $Impact
    if (!$closures.ContainsKey($Impact)) { throw "Unknown graph ID: $Impact" }
    $affected = [HashSet[string]]::new([StringComparer]::Ordinal)
    [void]$affected.Add($Impact)
    foreach ($entry in $order.GetEnumerator()) {
        foreach ($ref in $entry.Value) {
            if (!$affected.Contains($ref)) { continue }
            [void]$affected.Add($entry.Key)
            $map = $closures[$entry.Key]
            $label = if ($map['rgb'] -and $map['scene'] -and $map['texture']) { 'root' } else { 'partial' }
            "$label $($entry.Key)"
            break
        }
    }
    return
}
$selected = [ordered]@{}
foreach ($type in 'rgb','scene','texture','audio') {
    $id = $closures[$AssetGroup][$type]
    if ($id) {
        $selected[$type] = $leaves[$id].Value
        if ($Inspect) { "$AssetGroup $type $id $($assets[$id][$type])" }
    }
}
if (!$Inspect) {
    return @{Default=$doc['default']; Assets=$leaves; Packages=$order; Selected=$selected; Group=$AssetGroup; Slots=$closures}
}
