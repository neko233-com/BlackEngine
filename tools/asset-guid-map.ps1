#requires -Version 7.5
# One checked index per authoring invocation. Never retain another project's map.
$script:guidBase = $null
$script:guidMap = $null
function Resolve-GuidAsset([string]$Base, [string]$Guid) {
    if ($null -eq $script:guidMap -or $script:guidBase -cne $Base) {
        $map = [Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
        $stack = [Collections.Generic.Stack[string]]::new()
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
                if ($rel.Length -gt 4089 -or $entry.Name.Length -gt 255) { throw 'Asset metadata path too long' } # assets/ + relative <= 4096 UTF-16 units
                if ($entry.PSIsContainer) {
                    $stack.Push($entry.FullName)
                    continue
                }
                if (!$entry.Name.EndsWith('.meta',[StringComparison]::Ordinal)) { continue }
                $count++
                if ($count -gt 65536) { throw 'Too many asset metadata files' }
                if ($entry.Length -gt 1024) { throw "Invalid asset metadata: $rel" }
                $body = [IO.File]::ReadAllText($entry.FullName,[Text.UTF8Encoding]::new($false,$true))
                $metaDoc = $null
                try {
                    $metaDoc = [Text.Json.JsonDocument]::Parse($body,$opts)
                    if ($metaDoc.RootElement.ValueKind -ne [Text.Json.JsonValueKind]::Object) { throw 'Expected object' }
                    $keys = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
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
