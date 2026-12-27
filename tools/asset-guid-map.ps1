#requires -Version 7.5
# One checked index per authoring invocation. Never retain another project's map.
$script:guidBase = $null
$script:guidMap = $null
# Import policy belongs to the source, not to a machine or the last build.
function New-BeTextureSettings {
    [ordered]@{android='astc';ios='astc';windows='bc7';macos='rgba8';linux='rgba8';web='rgba8';wechat='rgba8';douyin='rgba8';taptap='rgba8'}
}
function Test-BeTextureSource([string]$Path) {
    return $Path -match '\.(?:png|webp|gif|jpe?g|bmp|tga|texture\.json|layers\.json)\z'
}
function Assert-BeTextureSetting([string]$Platform,[string]$Codec) {
    $allowed=New-BeTextureSettings
    if ($Platform -cnotin $allowed.Keys -or $Codec -cnotin 'rgba8',$allowed[$Platform]) {
        throw "Unsupported texture format '$Codec' on '$Platform'"
    }
}
function ConvertFrom-BeAssetMeta([string]$Body,[string]$Name) {
    $doc=$null
    try {
        $options=[Text.Json.JsonDocumentOptions]::new()
        $options.MaxDepth=4
        $doc=[Text.Json.JsonDocument]::Parse($Body,$options)
        $keys=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        $guid=$null;$format=$null;$settings=$null
        foreach($p in $doc.RootElement.EnumerateObject()){
            if(!$keys.Add($p.Name)){throw "Duplicate metadata property: $($p.Name)"}
            if($p.Name -ceq 'guid'){$guid=$p.Value.GetString()}
            elseif($p.Name -ceq 'format'){$format=$p.Value.GetString()}
            elseif($p.Name -ceq 'texture'){
                $settings=New-BeTextureSettings
                $targets=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
                foreach($pair in $p.Value.EnumerateObject()){
                    if(!$targets.Add($pair.Name)){throw "Duplicate texture target: $($pair.Name)"}
                    $codec=$pair.Value.GetString()
                    Assert-BeTextureSetting $pair.Name $codec
                    $settings[$pair.Name]=$codec
                }
                if(!$targets.Count){throw 'Empty texture policy'}
            }else{throw "Unexpected metadata property: $($p.Name)"}
        }
        if($format -cne 'be.asset/1' -or !$guid -or $guid -cnotmatch '\A[0-9a-f]{12}4[0-9a-f]{3}[89ab][0-9a-f]{15}\z'){
            throw 'Invalid metadata format or GUID'
        }
        return @{guid=$guid;texture=$settings}
    }catch{throw "Invalid asset metadata ${Name}: $($_.Exception.Message)"}
    finally{if($doc){$doc.Dispose()}}
}

function Resolve-GuidAsset([string]$Base, [string]$Guid) {
    if ($null -eq $script:guidMap -or $script:guidBase -cne $Base) {
        $map = [Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
        $stack = [Collections.Generic.Stack[string]]::new()
        $stack.Push($Base)
        $count = 0
        # Fast path for the two exact records emitted by ensure. Keep all
        # overrides, old formatting and unknown fields on the strict parser.
        $defaults = [regex]::Escape((New-BeTextureSettings | ConvertTo-Json -Compress))
        $canonical = [regex]::new('\A\{"format":"be\.asset/1","guid":"([0-9a-f]{12}4[0-9a-f]{3}[89ab][0-9a-f]{15})"(?:,"texture":'+$defaults+')?\}\r?\n?\z')
        $utf8=[Text.UTF8Encoding]::new($false,$true)
        while ($stack.Count) {
            $dir = $stack.Pop()
            foreach ($entry in [IO.DirectoryInfo]::new($dir).EnumerateFileSystemInfos()) {
                if ($entry.Name.EndsWith("~",[StringComparison]::Ordinal)) { continue }
                if ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Asset link' }
                $rel = [IO.Path]::GetRelativePath($Base,$entry.FullName).Replace('\','/')
                if ($rel.Length -gt 4089 -or $entry.Name.Length -gt 255) { throw 'Asset metadata path too long' } # assets/ + relative <= 4096 UTF-16 units
                if ($entry -is [IO.DirectoryInfo]) {
                    $stack.Push($entry.FullName)
                    continue
                }
                if (!$entry.Name.EndsWith('.meta',[StringComparison]::Ordinal)) { continue }
                $count++
                if ($count -gt 65536) { throw 'Too many asset metadata files' }
                if ($entry.Length -gt 1024) { throw "Invalid asset metadata: $rel" }
                $body = [IO.File]::ReadAllText($entry.FullName,$utf8)
                $match=$canonical.Match($body)
                if ($match.Success) { $g=$match.Groups[1].Value }
                else { $g=(ConvertFrom-BeAssetMeta $body $rel).guid }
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
