#requires -Version 7.5
# Stable per-asset GUID sidecars plus rename/move refactoring for project JSON documents.
# Authoring formats stay path-based; refactor rewrites every supported reference atomically.
param(
    [Parameter(Mandatory)][ValidateSet('ensure','verify','resolve','refs','pin','rename','move','texture')][string]$Action,
    [Parameter(Mandatory)][string]$Project,
    [string]$Source,
    [string]$Target,[string]$Codec,
    [switch]$Preview,
    [string]$Expect
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/player-boundary.ps1"
. "$PSScriptRoot/asset-guid-map.ps1"

$script:GuidPattern = '\A[0-9a-f]{12}4[0-9a-f]{3}[89ab][0-9a-f]{15}\z'
$script:MetaFormat = 'be.asset/1'
$script:ResultFormat = 'blackengine.asset/1'
$script:Utf8 = [Text.UTF8Encoding]::new($false, $true)
$script:JsonOptions = [Text.Json.JsonDocumentOptions]::new()
$script:JsonOptions.MaxDepth = 64
$script:DirectoryCache = @{}
if (($Preview -or $PSBoundParameters.ContainsKey('Expect')) -and $Action -notin 'rename','move') {
    throw 'Preview and Expect require asset rename or move'
}
if ($PSBoundParameters.ContainsKey('Expect') -and ($Preview -or $Expect -cnotmatch '\A[0-9a-f]{64}\z')) {
    throw 'Asset apply requires a lowercase SHA-256 preview and no Preview switch'
}

function Resolve-ProjectRoot([string]$Path) {
    $full = [IO.Path]::GetFullPath($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path))
    $full = [IO.Path]::TrimEndingDirectorySeparator($full)
    $item = Get-Item -LiteralPath $full -Force
    if (!$item.PSIsContainer) { throw 'Expected a project directory' }
    $cursor = $item
    while ($cursor) {
        if ($cursor.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Linked directory in project root' }
        $cursor = $cursor.Parent
    }
    $manifest = [IO.Path]::Combine($full, 'blackengine.project.json')
    if (![IO.File]::Exists($manifest)) { throw 'Missing blackengine.project.json' }
    $file = Get-Item -LiteralPath $manifest -Force
    if ($file.PSIsContainer -or $file.Length -gt 16384 -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw 'Invalid project manifest'
    }
    return $full
}

function Read-StableText([string]$Path, [long]$Limit) {
    $item = Get-Item -LiteralPath $Path -Force
    if ($item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Linked or invalid text file: $Path" }
    if ($item.Length -gt $Limit) { throw "Document too large: $Path" }
    $bytes = [IO.File]::ReadAllBytes($Path)
    $bom = $bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF
    $offset = if ($bom) { 3 } else { 0 }
    $text = $script:Utf8.GetString($bytes, $offset, $bytes.Length - $offset)
    return @{ Text = $text; Bom = $bom; Length = $bytes.Length }
}

# Use the same short staging names in both directions. An accepted leaf can
# already occupy all 255 units when its metadata suffix is included.
function Move-AssetPair([string]$From, [string]$To, [bool]$CaseOnly) {
    $fileAt=$From
    $metaAt=$From+'.meta'
    $tmp=[IO.Path]::Combine([IO.Path]::GetDirectoryName($From),'.be-move-'+[guid]::NewGuid().ToString('N'))
    try {
        if ($CaseOnly) {
            [IO.File]::Move($fileAt,$tmp)
            $fileAt=$tmp
            [IO.File]::Move($metaAt,$tmp+'.meta')
            $metaAt=$tmp+'.meta'
        }
        [IO.File]::Move($fileAt,$To)
        $fileAt=$To
        [IO.File]::Move($metaAt,$To+'.meta')
    } catch {
        $failure=$_
        $issues=[Collections.Generic.List[string]]::new()
        try {
            if ($CaseOnly -and $fileAt -ceq $To) {
                [IO.File]::Move($fileAt,$tmp)
                $fileAt=$tmp
            }
            if ($fileAt -cne $From) { [IO.File]::Move($fileAt,$From) }
        } catch { $issues.Add($_.Exception.Message) }
        try { if ($metaAt -cne ($From+'.meta')) { [IO.File]::Move($metaAt,$From+'.meta') } }
        catch { $issues.Add($_.Exception.Message) }
        if ($issues.Count) { throw "$($failure.Exception.Message) Asset recovery incomplete. $($issues -join ' | ')" }
        throw $failure
    }
}

function Write-AtomicFile([string]$Path, [byte[]]$Bytes, [bool]$Overwrite, [string]$ExpectedHash='') {
    $dir = [IO.Path]::GetDirectoryName($Path)
    # Sibling temporaries must fit even if the final sidecar uses all 255 units.
    for ($attempt = 0; $attempt -lt 8; $attempt++) {
        $tmp = [IO.Path]::Combine($dir, '.be-tmp-' + [guid]::NewGuid().ToString('N'))
        $owned=$false
        try {
            $stream = [IO.File]::Open($tmp, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None)
            $owned=$true
            try {
                $stream.Write($Bytes, 0, $Bytes.Length)
                $stream.Flush($true)
            } finally { $stream.Dispose() }
            # On POSIX, renaming a sibling can otherwise replace a document
            # held by a cooperating reader. Hold the old file across rename.
            # Windows requires delete sharing for our own atomic replacement.
            $current=$null
            try {
                if ($Overwrite) {
                    $share=if ($IsWindows) {[IO.FileShare]::Delete} else {[IO.FileShare]::None}
                    $current=[IO.File]::Open($Path,[IO.FileMode]::Open,[IO.FileAccess]::ReadWrite,$share)
                    if ($ExpectedHash -and [Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($current)) -cne $ExpectedHash) {
                        throw "Document changed during asset refactor: $Path"
                    }
                }
                [IO.File]::Move($tmp, $Path, $Overwrite)
            } finally { if ($null -ne $current) { $current.Dispose() } }
            return
        } catch {
            if ($owned -and [IO.File]::Exists($tmp)) {
                try { [IO.File]::Delete($tmp) } catch { }
            }
            $cause = $_.Exception.GetBaseException()
            if ($Overwrite -or $attempt -ge 7 -or ($cause.HResult -band 65535) -notin 5, 32, 33) { throw }
            Start-Sleep -Milliseconds (80 * (1 -shl $attempt))
        }
    }
}

function ConvertTo-TextBytes([string]$Text, [bool]$Bom) {
    $enc = [Text.UTF8Encoding]::new($false)
    $body = $enc.GetBytes($Text)
    if (!$Bom) { return $body }
    $all = [byte[]]::new($body.Length + 3)
    $all[0] = 0xEF; $all[1] = 0xBB; $all[2] = 0xBF
    [Array]::Copy($body, 0, $all, 3, $body.Length)
    return $all
}

function Get-RefactorHash([byte[]]$Bytes) {
    return [Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($Bytes))
}

function Get-RefactorFileHash([string]$Path) {
    $item = Get-Item -LiteralPath $Path -Force
    if ($item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Linked or invalid asset: $Path" }
    $stream=[IO.File]::Open($Path,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
    try { return [Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($stream)) }
    finally { $stream.Dispose() }
}

function Get-MetaText([string]$Guid,$Settings) {
    $row=[ordered]@{format=$script:MetaFormat;guid=$Guid}
    if($Settings){$row.texture=$Settings}
    return ($row | ConvertTo-Json -Depth 4 -Compress) + "`n"
}

function Read-MetaGuid([string]$MetaPath, [string]$MetaRel) {
    $file=Read-StableText $MetaPath 1024
    return (ConvertFrom-BeAssetMeta $file.Text $MetaRel).guid
}

function Set-TexturePolicy([string]$Root) {
    Assert-BeTextureSetting $Target $Codec
    $hit=$null
    # Editing a known path is local. Only a GUID lookup or allocation
    # requires the full uniqueness check across the project.
    if ($Source.StartsWith('assets/',[StringComparison]::Ordinal)) {
        $rel=Assert-ProjectRelativePath $Source 'texture path'
        if (!(Test-ExactProjectFile $Root $rel)){throw "Asset not found: $rel"}
        $path=[IO.Path]::Combine($Root,$rel+'.meta')
        if(Test-ExactProjectFile $Root ($rel+'.meta')){
            $hit=@{Rel=$rel;Guid=Read-MetaGuid $path ($rel+'.meta')}
        }
    }
    if(!$hit){
        $state=Get-ProjectState $Root -AllowMissing
        $hit=Resolve-AssetSelector $state $Source
    }
    if(!(Test-BeTextureSource $hit.Rel)){throw 'Expected a texture or layer descriptor'}
    $path=[IO.Path]::Combine($Root,$hit.Rel+'.meta')
    $settings=New-BeTextureSettings
    $guid=$hit.Guid
    $previous=''
    $changed=$true
    if ($guid) {
        $previous=Get-RefactorFileHash $path
        $meta=ConvertFrom-BeAssetMeta (Read-StableText $path 1024).Text $hit.Rel
        if($meta.guid -cne $guid){throw 'Asset identity changed during import'}
        if($meta.texture){$settings=$meta.texture;$changed=$settings[$Target] -cne $Codec}
    }else{$guid=Get-NewGuid $state}
    $settings[$Target]=$Codec
    if($changed){
        Write-AtomicFile $path ($script:Utf8.GetBytes((Get-MetaText $guid $settings))) ($previous -ne '') $previous
    }
    [ordered]@{format=$script:ResultFormat;action='texture';path=$hit.Rel;guid=$guid;changed=$changed;texture=$settings}
}
function Get-ProjectState([string]$Root, [switch]$AllowMissing) {
    $assetsDir = [IO.Path]::Combine($Root, 'assets')
    if (![IO.Directory]::Exists($assetsDir)) { throw 'Missing assets directory' }
    $assetsItem = Get-Item -LiteralPath $assetsDir -Force
    if ($assetsItem.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Linked assets directory' }
    $assetRels = [Collections.Generic.List[string]]::new()
    $metaRels = [Collections.Generic.List[string]]::new()
    $dirRels = [Collections.Generic.List[string]]::new()
    $stack = [Collections.Generic.Stack[string]]::new()
    $stack.Push($assetsDir)
    while ($stack.Count) {
        $dir = $stack.Pop()
        foreach ($entry in Get-ChildItem -LiteralPath $dir -Force) {
            if ($entry.Name.EndsWith('~', [StringComparison]::Ordinal)) { continue }
            if ($entry.Name.StartsWith('_') -or ($entry.PSIsContainer -and $entry.Name -match '^pm[. ]*$')) {continue}
            $rel = [IO.Path]::GetRelativePath($Root, $entry.FullName).Replace('\', '/')
            if ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Linked asset path: $rel" }
            if ($entry.PSIsContainer) {
                if ($rel.Length -gt 4096 -or $entry.Name.Length -gt 255) {throw "Asset directory path too long: $rel"}
                $dirRels.Add($rel)
                $stack.Push($entry.FullName)
                continue
            }
            $isMeta = $rel.EndsWith('.meta', [StringComparison]::Ordinal)
            $reserve = if ($isMeta) { 0 } else { 5 }
            if (($rel.Length + $reserve) -gt 4096 -or ($entry.Name.Length + $reserve) -gt 255) { throw "Asset path too long: $rel" }
            if ($isMeta) { $metaRels.Add($rel) }
            else { $assetRels.Add($rel) }
        }
    }
    $sorted = [string[]]$assetRels.ToArray()
    [Array]::Sort($sorted, [StringComparer]::Ordinal)
    $metaSet = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($rel in $metaRels) { [void]$metaSet.Add($rel) }
    $assetSet = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($rel in $sorted) { [void]$assetSet.Add($rel) }
    foreach ($rel in $metaRels) {
        $owner = $rel.Substring(0, $rel.Length - 5)
        if (!$assetSet.Contains($owner)) { throw "Orphan asset metadata: $rel" }
    }
    $assets = [Collections.Generic.List[object]]::new()
    $missing = [Collections.Generic.List[string]]::new()
    $guidByRel = [Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
    $relByGuid = [Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
    foreach ($rel in $sorted) {
        $metaRel = $rel + '.meta'
        $full = [IO.Path]::Combine($Root, $rel)
        $metaFull = [IO.Path]::Combine($Root, $metaRel)
        if (!$metaSet.Contains($metaRel)) {
            if (!$AllowMissing) { throw "Missing asset metadata for $rel. Run be asset ensure PROJECT first." }
            $missing.Add($rel)
            $assets.Add(@{ Rel = $rel; MetaRel = $metaRel; Full = $full; MetaFull = $metaFull; Guid = $null })
            continue
        }
        $guid = Read-MetaGuid $metaFull $metaRel
        if ($relByGuid.ContainsKey($guid)) {
            throw "Duplicate asset GUID ${guid}: $($relByGuid[$guid]) and $rel"
        }
        $relByGuid.Add($guid, $rel)
        $guidByRel.Add($rel, $guid)
        $assets.Add(@{ Rel = $rel; MetaRel = $metaRel; Full = $full; MetaFull = $metaFull; Guid = $guid })
    }
    return @{
        Assets = $assets
        AssetSet = $assetSet
        MetaSet = $metaSet
        DirRels = $dirRels
        Missing = $missing
        GuidByRel = $guidByRel
        RelByGuid = $relByGuid
    }
}

function Assert-ProjectRelativePath([string]$Value, [string]$Label) {
    if ([string]::IsNullOrEmpty($Value) -or $Value.Contains('\') -or $Value.StartsWith('/') -or $Value -match '\A[A-Za-z]:') {
        throw "Expected forward-slash project path for $Label"
    }
    if ($Value -match '[\x00-\x1f<>:"|?*]') { throw "Invalid character in $Label" }
    if ($Value.Length -gt 4091 -or [IO.Path]::GetFileName($Value).Length -gt 250) {throw "Asset path too long for .meta in $Label"}
    [string[]]$parts = $Value.Split('/')
    foreach ($part in $parts) {
        if (!$part -or $part.Length -gt 255 -or $part -eq '.' -or $part -eq '..' -or $part.EndsWith(' ') -or $part.EndsWith('.')) {
            throw "Unsafe path component in $Label"
        }
        if ($part.Split('.')[0] -match '\A(con|prn|aux|nul|conin\$|conout\$|(?:com|lpt)[0-9¹²³])\s*\z') { throw "Reserved path component in $Label" }
    }
    if ($parts[0] -cne 'assets' -or $parts.Length -lt 2) { throw "$Label must be under assets/" }
    if ($Value.EndsWith('.meta', [StringComparison]::Ordinal)) { throw "$Label cannot be a metadata sidecar" }
    return $Value
}

function Assert-AssetName([string]$Name) {
    if ([string]::IsNullOrEmpty($Name) -or $Name.Contains('/') -or $Name.Contains('\') -or $Name -eq '.' -or $Name -eq '..' -or
        $Name -match '[\x00-\x1f<>:"|?*]' -or $Name.EndsWith(' ') -or $Name.EndsWith('.')) {
        throw 'Invalid asset file name'
    }
    if ($Name.Split('.')[0] -match '\A(con|prn|aux|nul|conin\$|conout\$|(?:com|lpt)[0-9¹²³])\s*\z') { throw 'Reserved asset file name' }
    if ($Name.EndsWith('.meta', [StringComparison]::Ordinal)) { throw 'Asset name cannot be a metadata sidecar' }
    return $Name
}

function ConvertFrom-JsonString([string]$Token) {
    $doc = [Text.Json.JsonDocument]::Parse($Token)
    try {
        if ($doc.RootElement.ValueKind -ne [Text.Json.JsonValueKind]::String) { throw 'Expected JSON string' }
        return $doc.RootElement.GetString()
    } finally { $doc.Dispose() }
}

function Format-JsonString([string]$Value) {
    $sb = [Text.StringBuilder]::new($Value.Length + 2)
    [void]$sb.Append('"')
    foreach ($ch in $Value.ToCharArray()) {
        $code = [int]$ch
        if ($ch -eq '"') { [void]$sb.Append('\"') }
        elseif ($ch -eq '\') { [void]$sb.Append('\\') }
        elseif ($code -lt 0x20) { [void]$sb.Append('\u' + $code.ToString('x4')) }
        else { [void]$sb.Append($ch) }
    }
    [void]$sb.Append('"')
    return $sb.ToString()
}

function Resolve-ReferencePath([string]$BaseDir, [string]$Value, [bool]$RootStyle) {
    if ([string]::IsNullOrEmpty($Value) -or $Value -match '[\x00-\x1f]') { throw 'Empty or invalid reference' }
    $text = $Value.Replace('\', '/')
    if ($text.StartsWith('/') -or $text -match '\A[A-Za-z]:') { throw 'Absolute reference' }
    $segments = [Collections.Generic.List[string]]::new()
    if (!$RootStyle -and $BaseDir) {
        foreach ($part in $BaseDir.Split('/')) { $segments.Add($part) }
    }
    foreach ($part in $text.Split('/')) {
        if ($part -eq '' -or $part -eq '.') { continue }
        if ($part -eq '..') {
            if ($segments.Count -eq 0) { throw 'Reference escapes project root' }
            $segments.RemoveAt($segments.Count - 1)
            continue
        }
        if ($part.IndexOfAny([IO.Path]::GetInvalidFileNameChars()) -ge 0) { throw 'Invalid path character in reference' }
        $segments.Add($part)
    }
    if ($segments.Count -eq 0) { throw 'Empty reference' }
    return ($segments -join '/')
}

function Get-RelativeReference([string]$BaseDir, [string]$TargetRel) {
    [string[]]$from = @()
    if ($BaseDir) { $from = [string[]]$BaseDir.Split('/') }
    [string[]]$to = [string[]]$TargetRel.Split('/')
    $same = 0
    while ($same -lt $from.Length -and $same -lt $to.Length -and $from[$same] -ceq $to[$same]) { $same++ }
    $parts = [Collections.Generic.List[string]]::new()
    for ($i = $same; $i -lt $from.Length; $i++) { $parts.Add('..') }
    for ($i = $same; $i -lt $to.Length; $i++) { $parts.Add($to[$i]) }
    return ($parts -join '/')
}

function Format-ReferenceValue([string]$Original, [string]$Computed) {
    if ($Original.StartsWith('./') -and !$Computed.StartsWith('.')) { return './' + $Computed }
    return $Computed
}

function Test-ScenePathReference([string]$Value) {
    return $Value.Contains('/') -or $Value.Contains('\') -or $Value -match '\.[A-Za-z0-9]{1,16}\z'
}

function Read-JsonFormat([string]$Text, [string]$Rel) {
    $doc = $null
    try {
        $doc = [Text.Json.JsonDocument]::Parse($Text, $script:JsonOptions)
        $kind = $doc.RootElement.ValueKind
        $format = ''
        if ($kind -eq [Text.Json.JsonValueKind]::Object) {
            $found=$false
            foreach ($prop in $doc.RootElement.EnumerateObject()) {
                if ($prop.Name -cne 'format') { continue }
                if ($found) { throw 'Duplicate document format' }
                $found=$true
                if ($prop.Value.ValueKind -eq [Text.Json.JsonValueKind]::String) { $format = $prop.Value.GetString() }
            }
        }
        return @{ ValueKind = $kind; Format = $format }
    } catch {
        throw "Invalid JSON document $Rel"
    } finally {
        if ($doc) { $doc.Dispose() }
    }
}

function Get-ProjectDocuments([string]$Root, [object]$State) {
    $documents = [Collections.Generic.List[object]]::new()
    $references = [Collections.Generic.List[object]]::new()
    # Project manifest uses paths relative to the project root.
    $manifestFull = [IO.Path]::Combine($Root, 'blackengine.project.json')
    $manifest = Read-StableText $manifestFull 16384
    $null = Read-JsonFormat $manifest.Text 'blackengine.project.json'
    $manifestDoc = @{
        Rel = 'blackengine.project.json'; Kind = 'project'; Style = 'root'; BaseDir = ''
        Text = $manifest.Text; Bom = $manifest.Bom; Refs = [Collections.Generic.List[object]]::new()
    }
    $manifestPattern = '"entry"\s*:\s*("(?:[^"\\]|\\.)*")|"scene"\s*:\s*("(?:[^"\\]|\\.)*")|"graph"\s*:\s*("(?:[^"\\]|\\.)*")|"preview"\s*:\s*("(?:[^"\\]|\\.)*")|"gameplay"\s*:\s*("(?:[^"\\]|\\.)*")'
    foreach ($m in [regex]::Matches($manifest.Text, $manifestPattern)) {
        $group = $null; $field = $null
        foreach ($pair in @(@('entry', 1), @('scene', 2), @('graph', 3), @('preview', 4), @('gameplay', 5))) {
            $g = $m.Groups[$pair[1]]
            if ($g.Success) { $group = $g; $field = $pair[0]; break }
        }
        $raw = $group.Value
        $value = ConvertFrom-JsonString $raw
        if ($value.StartsWith('guid:', [StringComparison]::Ordinal)) {
            throw "Manifest references must remain project-relative paths in blackengine.project.json ($field): $value"
        }
        try { $target = Resolve-ReferencePath '' $value $true }
        catch { throw "Invalid asset reference in blackengine.project.json ($field): $value" }
        $ref = @{ DocRel = 'blackengine.project.json'; Field = $field; Value = $value; Raw = $raw; BaseDir = ''; Style = 'root'; Index = $group.Index; Length = $group.Length; Target = $target; GuidRef = $null }
        $manifestDoc.Refs.Add($ref); $references.Add($ref)
    }
    $documents.Add($manifestDoc)
    foreach ($asset in $State.Assets) {
        $rel = $asset.Rel
        $isJson = $rel.EndsWith('.json', [StringComparison]::OrdinalIgnoreCase)
        $isScene = $rel.EndsWith('.scene', [StringComparison]::OrdinalIgnoreCase)
        if (!$isJson -and !$isScene) { continue }
        $strict = $rel.EndsWith('.graph.json', [StringComparison]::OrdinalIgnoreCase) -or
            $rel.EndsWith('.layers.json', [StringComparison]::OrdinalIgnoreCase) -or
            $rel.EndsWith('.catalog.json', [StringComparison]::OrdinalIgnoreCase) -or
            $rel.EndsWith('.scene.json', [StringComparison]::OrdinalIgnoreCase)
        $item = Get-Item -LiteralPath $asset.Full -Force
        if ($item.Length -gt 16MB) {
            if ($strict) { throw "Document too large: $rel" }
            continue
        }
        $file = Read-StableText $asset.Full 16MB
        $trim = $file.Text.TrimStart()
        if ($trim.Length -eq 0) { if ($strict) { throw "Invalid JSON document $rel" }; continue }
        if ($trim[0] -ne '{' -and $trim[0] -ne '[') {
            if ($strict) { throw "Invalid JSON document $rel" }
            continue
        }
        $info = Read-JsonFormat $file.Text $rel
        $kind = $null
        if ($info.ValueKind -eq [Text.Json.JsonValueKind]::Object) {
            if ($info.Format -ceq 'blackengine.graph/1') { $kind = 'graph' }
            elseif ($info.Format -ceq 'be.layers/1') { $kind = 'layers' }
            elseif ($info.Format -ceq 'be.scene/1') { $kind = 'scene' }
        } elseif ($info.ValueKind -eq [Text.Json.JsonValueKind]::Array -and $rel.EndsWith('.catalog.json', [StringComparison]::OrdinalIgnoreCase)) {
            $kind = 'catalog'
        }
        if (!$kind) { continue }
        $baseDir = [IO.Path]::GetDirectoryName($rel)
        if ($baseDir) { $baseDir = $baseDir.Replace('\', '/') }
        $doc = @{ Rel = $rel; Kind = $kind; Style = 'relative'; BaseDir = $baseDir; Text = $file.Text; Bom = $file.Bom; Refs = [Collections.Generic.List[object]]::new() }
        $pattern = $null
        if ($kind -eq 'graph') { $pattern = '"(?<id>[a-z][a-z0-9_-]{0,31})"\s*:\s*\{\s*"(?<kind>scene|texture|audio)"\s*:\s*(?<value>"(?:[^"\\]|\\.)*")' }
        elseif ($kind -eq 'layers') { $pattern = '"(?<kind>source)"\s*:\s*(?<value>"(?:[^"\\]|\\.)*")' }
        elseif ($kind -eq 'catalog') { $pattern = '"(?<kind>file)"\s*:\s*(?<value>"(?:[^"\\]|\\.)*")' }
        elseif ($kind -eq 'scene') { $pattern = '"(?<kind>mesh)"\s*:\s*(?<value>"(?:[^"\\]|\\.)*")' }
        $serial = 0
        $pathTargets=[Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
        foreach ($m in [regex]::Matches($file.Text, $pattern)) {
            $serial++
            $group = $m.Groups['value']
            $raw = $group.Value
            $value = ConvertFrom-JsonString $raw
            if ($kind -eq 'scene' -and !$value.StartsWith('guid:', [StringComparison]::Ordinal) -and !(Test-ScenePathReference $value)) { continue }
            $field = switch ($kind) {
                'graph' { 'assets.' + $m.Groups['id'].Value + '.' + $m.Groups['kind'].Value }
                'layers' { 'layers[' + ($serial - 1) + '].source' }
                'catalog' { 'catalog[' + ($serial - 1) + '].file' }
                'scene' { 'nodes[' + ($serial - 1) + '].mesh' }
            }
            if ($kind -in @('graph','layers','catalog','scene') -and $value -cmatch '\Aguid:([0-9a-f]{12}4[0-9a-f]{3}[89ab][0-9a-f]{15})\z') {
                $guidRef = $Matches[1]
                if (!$State.RelByGuid.ContainsKey($guidRef)) { throw "Unknown asset GUID reference in $rel ($field): $guidRef" }
                $target = $State.RelByGuid[$guidRef]
                $ref = @{ DocRel = $rel; Field = $field; Value = $value; Raw = $raw; BaseDir = $baseDir; Style = 'relative'; Index = $group.Index; Length = $group.Length; Target = $target; GuidRef = $guidRef }
            } elseif ($kind -in @('graph','layers','catalog','scene') -and $value.StartsWith('guid:', [StringComparison]::Ordinal)) {
                throw "Invalid asset reference in $rel ($field): $value"
            } else {
                $target = $null
                if (!$pathTargets.TryGetValue($value,[ref]$target)) {
                    try { $target = Resolve-ReferencePath $baseDir $value $false }
                    catch { throw "Invalid asset reference in $rel ($field): $value" }
                    $pathTargets.Add($value,$target)
                }
                $ref = @{ DocRel = $rel; Field = $field; Value = $value; Raw = $raw; BaseDir = $baseDir; Style = 'relative'; Index = $group.Index; Length = $group.Length; Target = $target; GuidRef = $null }
            }
            $doc.Refs.Add($ref); $references.Add($ref)
        }
        $documents.Add($doc)
    }
    return @{ Documents = $documents; References = $references }
}

function Get-DirectoryNames([string]$Dir) {
    if ($script:DirectoryCache.ContainsKey($Dir)) { return $script:DirectoryCache[$Dir] }
    $set = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    if (![IO.Directory]::Exists($Dir)) { throw "Missing directory: $Dir" }
    foreach ($full in [IO.Directory]::EnumerateFileSystemEntries($Dir)) {
        [void]$set.Add([IO.Path]::GetFileName($full))
    }
    $script:DirectoryCache[$Dir] = $set
    return $set
}

function Test-ExactProjectFile([string]$Root, [string]$Rel) {
    [string[]]$parts = $Rel.Split('/')
    $cursor = $Root
    for ($i = 0; $i -lt $parts.Length; $i++) {
        $part = $parts[$i]
        $names = Get-DirectoryNames $cursor
        if (!$names.Contains($part)) { return $false }
        $next = [IO.Path]::Combine($cursor, $part)
        $entry = Get-Item -LiteralPath $next -Force
        if ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Linked asset reference: $Rel" }
        if ($i -eq $parts.Length - 1) { return !$entry.PSIsContainer }
        if (!$entry.PSIsContainer) { return $false }
        $cursor = $next
    }
    return $false
}

function Assert-ReferenceIntegrity([string]$Root, [object]$Scan) {
    $missing = [Collections.Generic.List[string]]::new()
    $targets=[Collections.Generic.Dictionary[string,bool]]::new([StringComparer]::Ordinal)
    foreach ($ref in $Scan.References) {
        $exists=$false
        if (!$targets.TryGetValue($ref.Target,[ref]$exists)) {
            $exists=Test-ExactProjectFile $Root $ref.Target
            $targets.Add($ref.Target,$exists)
        }
        if (!$exists) {
            $missing.Add("$($ref.DocRel) [$($ref.Field)] -> $($ref.Value)")
        }
    }
    if ($missing.Count) {
        $sample = @($missing | Select-Object -First 8) -join '; '
        throw "Missing or wrong-case asset references ($($missing.Count)): $sample"
    }
}

function Get-ScanCounts([object]$Scan) {
    $files = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($ref in $Scan.References) { [void]$files.Add($ref.DocRel) }
    return @{ References = $Scan.References.Count; Files = $files.Count }
}

function Resolve-AssetSelector([object]$State, [string]$Selector) {
    if ([string]::IsNullOrEmpty($Selector)) { throw 'Missing asset path or GUID' }
    if ($Selector -cmatch $script:GuidPattern) {
        if (!$State.RelByGuid.ContainsKey($Selector)) { throw "Unknown asset GUID: $Selector" }
        return @{ Guid = $Selector; Rel = $State.RelByGuid[$Selector] }
    }
    $rel = Assert-ProjectRelativePath $Selector 'asset path'
    if (!$State.AssetSet.Contains($rel)) { throw "Asset not found: $rel" }
    return @{ Guid = $State.GuidByRel[$rel]; Rel = $rel }
}

function Get-NewGuid([object]$State) {
    for ($i = 0; $i -lt 16; $i++) {
        $guid = [guid]::NewGuid().ToString('N')
        if ($guid -cmatch $script:GuidPattern -and !$State.RelByGuid.ContainsKey($guid)) { return $guid }
    }
    throw 'Unable to allocate a unique asset GUID'
}

function Assert-FormatReference([string]$Kind, [string]$Field, [string]$Value) {
    $named = '\A(con|prn|aux|nul|conin\$|conout\$|(?:com|lpt)[0-9¹²³])\s*(\.|\z)'
    if ($Kind -in @('graph', 'scene', 'layers', 'catalog', 'project')) {
        if ($Value.StartsWith('/') -or $Value.StartsWith('../') -or $Value.StartsWith('./')) {
            throw "Refactor would produce an invalid $Kind path for \${Field}: $Value"
        }
    }
    if ($Kind -eq 'catalog') {
        if ($Value.Length -gt 512) { throw "Refactor would produce an oversized catalog path for \${Field}: $Value" }
        [string[]]$parts = $Value.Split('/')
        if ($parts.Length -gt 24) { throw "Refactor would produce a deep catalog path for \${Field}: $Value" }
        foreach ($part in $parts) {
            if ($part.Length -gt 127 -or $part -cnotmatch '\A[\p{L}\p{Nd}_-][\p{L}\p{Nd}_. -]*\z' -or $part -match '[. ]\z' -or $part -match $named) {
                throw "Refactor would produce an invalid catalog path for \${Field}: $Value"
            }
        }
        return
    }
    if ($Kind -in @('graph', 'scene', 'layers', 'project')) {
        [string[]]$parts = $Value.Split('/')
        foreach ($part in $parts) {
            if ($part -cnotmatch '\A[\p{L}\p{N}_-][\p{L}\p{N}_. -]*\z' -or $part -match '[. ]\z' -or $part -match $named) {
                throw "Refactor would produce an invalid $Kind path for \${Field}: $Value"
            }
        }
        if ($Kind -eq 'layers' -and $Value -cnotmatch '\.(json|png|webp|gif|jpe?g|bmp|tga)\z') {
            throw "Refactor would produce an invalid layer source for \${Field}: $Value"
        }
        if ($Kind -eq 'scene' -and $Value -cnotmatch '\.glb\z') {
            throw "Refactor would produce an invalid model path for \${Field}: $Value"
        }
    }
}

function Get-ManifestLinks([string]$Root) {
    $file = Read-StableText ([IO.Path]::Combine($Root, 'blackengine.project.json')) 16384
    $doc = $null
    try {
        $doc = [Text.Json.JsonDocument]::Parse($file.Text, $script:JsonOptions)
        if ($doc.RootElement.ValueKind -ne [Text.Json.JsonValueKind]::Object) { throw 'Invalid project manifest' }
        $links = @{}
        foreach ($prop in $doc.RootElement.EnumerateObject()) {
            if ($prop.Name -cin @('scene', 'graph') -and $prop.Value.ValueKind -eq [Text.Json.JsonValueKind]::String) {
                $links[$prop.Name] = $prop.Value.GetString()
            }
        }
        return $links
    } finally { if ($doc) { $doc.Dispose() } }
}

function Invoke-Ensure([string]$Root) {
    $state = Get-ProjectState $Root -AllowMissing
    $created = 0; $existing = 0
    foreach ($asset in $state.Assets) {
        if ($asset.Guid) { $existing++; continue }
        $guid = Get-NewGuid $state
        $settings=if(Test-BeTextureSource $asset.Rel){New-BeTextureSettings}
        $bytes = $script:Utf8.GetBytes((Get-MetaText $guid $settings))
        Write-AtomicFile $asset.MetaFull $bytes $false
        $asset.Guid = $guid
        $state.RelByGuid.Add($guid, $asset.Rel)
        $state.GuidByRel.Add($asset.Rel, $guid)
        $created++
    }
    return [ordered]@{
        format = $script:ResultFormat; action = 'ensure'; assets = $state.Assets.Count; guids = $state.Assets.Count
        created = $created; existing = $existing
    }
}

function Invoke-Verify([string]$Root) {
    $state = Get-ProjectState $Root
    $scan = Get-ProjectDocuments $Root $state
    Assert-ReferenceIntegrity $Root $scan
    $counts = Get-ScanCounts $scan
    return [ordered]@{
        format = $script:ResultFormat; action = 'verify'; assets = $state.Assets.Count; guids = $state.Assets.Count
        references = $counts.References; files = $counts.Files
    }
}

function Invoke-Resolve([string]$Root) {
    $state = Get-ProjectState $Root
    $hit = Resolve-AssetSelector $state $Source
    return [ordered]@{ format = $script:ResultFormat; action = 'resolve'; guid = $hit.Guid; path = $hit.Rel }
}

function Invoke-Refs([string]$Root) {
    $state = Get-ProjectState $Root
    $scan = Get-ProjectDocuments $Root $state
    Assert-ReferenceIntegrity $Root $scan
    $filter = $null
    if ($Source) {
        $hit = Resolve-AssetSelector $state $Source
        $filter = $hit.Rel
    }
    $rows = [Collections.Generic.List[object]]::new()
    foreach ($ref in $scan.References) {
        if ($filter -and $ref.Target -cne $filter) { continue }
        $guid = ''
        if ($state.GuidByRel.ContainsKey($ref.Target)) { $guid = $state.GuidByRel[$ref.Target] }
        $rows.Add([ordered]@{ file = $ref.DocRel; field = $ref.Field; target = $ref.Target; guid = $guid; value = $ref.Value })
    }
    return [ordered]@{ format = $script:ResultFormat; action = 'refs'; count = $rows.Count; references = @($rows) }
}

function Invoke-Pin([string]$Root) {
    $state = Get-ProjectState $Root
    $filter = $null
    if ($Source) { $filter = (Resolve-AssetSelector $state $Source).Rel }
    $scan = Get-ProjectDocuments $Root $state
    Assert-ReferenceIntegrity $Root $scan
    $edits = [Collections.Generic.List[object]]::new()
    $rewriteCount = 0
    foreach ($doc in $scan.Documents) {
        if ($doc.Kind -cnotin @('graph','layers','catalog','scene')) { continue }
        $docEdits = [Collections.Generic.List[object]]::new()
        foreach ($ref in $doc.Refs) {
            if ($ref.GuidRef) { continue }
            if (!$state.GuidByRel.ContainsKey($ref.Target)) { continue }
            if ($filter -and $ref.Target -cne $filter) { continue }
            $newValue = 'guid:' + $state.GuidByRel[$ref.Target]
            if ($newValue -ceq $ref.Value) { continue }
            $docEdits.Add(@{ Index = $ref.Index; Length = $ref.Length; Value = $newValue; Field = $ref.Field })
        }
        if ($docEdits.Count -eq 0) { continue }
        $ordered = @($docEdits | Sort-Object { $_.Index } -Descending)
        $sb = [Text.StringBuilder]::new($doc.Text)
        foreach ($e in $ordered) {
            [void]$sb.Remove($e.Index, $e.Length)
            [void]$sb.Insert($e.Index, (Format-JsonString $e.Value))
            $rewriteCount++
        }
        $newText = $sb.ToString()
        $null = Read-JsonFormat $newText $doc.Rel
        $edits.Add(@{ DocRel = $doc.Rel; Text = $newText; Bom = $doc.Bom; OldText = $doc.Text; OldBom = $doc.Bom })
    }
    $written = [Collections.Generic.List[object]]::new()
    try {
        foreach ($edit in $edits) {
            $targetFull = [IO.Path]::Combine($Root, $edit.DocRel)
            Write-AtomicFile $targetFull (ConvertTo-TextBytes $edit.Text $edit.Bom) $true
            $written.Add(@{ Path = $targetFull; OldBytes = (ConvertTo-TextBytes $edit.OldText $edit.OldBom) })
        }
        $script:DirectoryCache.Clear()
        $newState = Get-ProjectState $Root
        $newScan = Get-ProjectDocuments $Root $newState
        Assert-ReferenceIntegrity $Root $newScan
    } catch {
        $failure = $_
        foreach ($w in $written) {
            try { Write-AtomicFile $w.Path $w.OldBytes $true } catch { }
        }
        throw $failure
    }
    return [ordered]@{ format = $script:ResultFormat; action = 'pin'; references = $rewriteCount; files = $edits.Count }
}

function Invoke-Refactor([string]$Root, [string]$Mode) {
    if ([string]::IsNullOrEmpty($Source) -or [string]::IsNullOrEmpty($Target)) { throw "Expected asset path and destination for $Mode" }
    $state = Get-ProjectState $Root
    $asset = Resolve-AssetSelector $state $Source
    $fromRel = $asset.Rel
    if ($Mode -eq 'rename') {
        $name = Assert-AssetName $Target
        $dir = [IO.Path]::GetDirectoryName($fromRel)
        if ($dir) { $dir = $dir.Replace('\', '/') }
        $toRel = if ($dir) { $dir + '/' + $name } else { $name }
    } else {
        $toRel = Assert-ProjectRelativePath $Target 'destination asset'
    }
    if ($Mode -eq 'rename') { $toRel = Assert-ProjectRelativePath $toRel 'destination asset' }
    if (Test-BeEditorPath $toRel) {throw 'Editor-only reference cannot be a runtime asset destination'}
    if ($toRel -ceq $fromRel) { throw 'Source and destination are identical' }
    $manifestLinks = Get-ManifestLinks $Root
    if ($manifestLinks.ContainsKey('scene') -and $manifestLinks.scene -ceq $fromRel) { throw "Project manifest fixes the startup scene at $fromRel" }
    if ($manifestLinks.ContainsKey('graph') -and $manifestLinks.graph -ceq $fromRel) { throw "Project manifest fixes the asset graph at $fromRel" }
    $caseOnly = $toRel.ToLowerInvariant() -ceq $fromRel.ToLowerInvariant()
    $lowerAssets = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($rel in $state.AssetSet) { [void]$lowerAssets.Add($rel) }
    $lowerMetas = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($rel in $state.MetaSet) { [void]$lowerMetas.Add($rel) }
    $lowerDirs = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $exactDirs = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    [void]$lowerDirs.Add('assets')
    [void]$exactDirs.Add('assets')
    foreach ($rel in $state.DirRels) { [void]$lowerDirs.Add($rel) }
    foreach ($rel in $state.DirRels) { [void]$exactDirs.Add($rel) }
    if (!$caseOnly) {
        if ($lowerAssets.Contains($toRel) -or $lowerMetas.Contains($toRel) -or $lowerMetas.Contains($toRel + '.meta') -or $lowerDirs.Contains($toRel)) {
            throw "Destination already exists: $toRel"
        }
    }
    # Validate the destination directory chain before any change.
    $toDir = [IO.Path]::GetDirectoryName($toRel).Replace('\', '/')
    $missingDirs = [Collections.Generic.List[string]]::new()
    if ($toDir -cne 'assets' -and !$toDir.StartsWith('assets/', [StringComparison]::Ordinal)) { throw 'Destination escapes assets/' }
    [string[]]$parts = $toDir.Split('/')
    $cursor = ''
    for ($i = 0; $i -lt $parts.Length; $i++) {
        $cursor = if ($cursor) { $cursor + '/' + $parts[$i] } else { $parts[$i] }
        if ($exactDirs.Contains($cursor)) { continue }
        if ($lowerDirs.Contains($cursor)) { throw "Destination directory differs in case: $cursor" }
        if ($lowerAssets.Contains($cursor) -or $lowerMetas.Contains($cursor) -or $lowerMetas.Contains($cursor + '.meta')) {
            throw "Destination parent is a file: $cursor"
        }
        $missingDirs.Add($cursor)
        [void]$lowerDirs.Add($cursor)
        [void]$exactDirs.Add($cursor)
    }
    # Reject destination path components blocked by existing files in any deeper directory.
    $scan = Get-ProjectDocuments $Root $state
    Assert-ReferenceIntegrity $Root $scan
    $guid = $asset.Guid
    $edits = [Collections.Generic.List[object]]::new()
    $review = $Preview -or $Expect
    $changes = [Collections.Generic.List[object]]::new()
    $documents = [Collections.Generic.List[object]]::new()
    $rewriteCount = 0
    foreach ($doc in $scan.Documents) {
        $movedDoc = $doc.Rel -ceq $fromRel
        $newDocRel = if ($movedDoc) { $toRel } else { $doc.Rel }
        $newBase = if ($movedDoc) { [IO.Path]::GetDirectoryName($toRel).Replace('\', '/') } else { $doc.BaseDir }
        $docEdits = [Collections.Generic.List[object]]::new()
        $relativePaths = [Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
        foreach ($ref in $doc.Refs) {
            if ($ref.GuidRef) { continue }
            $targetMoved = $ref.Target -ceq $fromRel
            if (!$movedDoc -and !$targetMoved) { continue }
            $mapped = if ($targetMoved) { $toRel } else { $ref.Target }
            if ($ref.Style -eq 'root') { $newValue = $mapped }
            else {
                $newValue = $null
                if (!$relativePaths.TryGetValue($mapped,[ref]$newValue)) {
                    $newValue=Get-RelativeReference $newBase $mapped
                    $relativePaths.Add($mapped,$newValue)
                }
            }
            $newValue = Format-ReferenceValue $ref.Value $newValue
            if ($newValue -ceq $ref.Value) { continue }
            Assert-FormatReference $doc.Kind $ref.Field $newValue
            $docEdits.Add(@{ Index = $ref.Index; Length = $ref.Length; Value = $newValue; Field = $ref.Field })
            if ($review) {
                $changes.Add([ordered]@{file=$doc.Rel;resultFile=$newDocRel;field=$ref.Field;before=$ref.Value;after=$newValue})
            }
        }
        if ($docEdits.Count -eq 0) { continue }
        $ordered = @($docEdits | Sort-Object { $_.Index } -Descending)
        $sb = [Text.StringBuilder]::new($doc.Text)
        foreach ($e in $ordered) {
            [void]$sb.Remove($e.Index, $e.Length)
            [void]$sb.Insert($e.Index, (Format-JsonString $e.Value))
            $rewriteCount++
        }
        $newText = $sb.ToString()
        $null = Read-JsonFormat $newText $newDocRel
        $old = ConvertTo-TextBytes $doc.Text $doc.Bom
        $next = ConvertTo-TextBytes $newText $doc.Bom
        $oldHash = Get-RefactorHash $old
        $newHash = Get-RefactorHash $next
        $edits.Add(@{ NewRel=$newDocRel; OldBytes=$old; NewBytes=$next; OldHash=$oldHash; NewHash=$newHash })
        if ($review) {
            $documents.Add([ordered]@{file=$doc.Rel;resultFile=$newDocRel;beforeSha256=$oldHash;afterSha256=$newHash})
        }
    }
    # Apply directory creation, file move and document edits with rollback.
    $createdDirs = [Collections.Generic.List[string]]::new()
    $moved = $false
    $written = [Collections.Generic.List[object]]::new()
    $fromFull = [IO.Path]::Combine($Root, $fromRel)
    $toFull = [IO.Path]::Combine($Root, $toRel)
    $result=[ordered]@{
        format = $script:ResultFormat; action = $Mode; guid = $guid; from = $fromRel; to = $toRel
        references = $rewriteCount; files = $edits.Count
    }
    $metaHash=''
    $assetHash=''
    if ($review) {
        $assetHash=Get-RefactorFileHash $fromFull
        $metaHash=Get-RefactorFileHash ($fromFull+'.meta')
        if ((Read-MetaGuid ($fromFull+'.meta') ($fromRel+'.meta')) -cne $guid) { throw 'Asset GUID changed during refactor planning' }
        $planInputs=[ordered]@{
            format='be.asset-refactor/1';project=$Root;action=$Mode;guid=$guid;from=$fromRel;to=$toRel
            assetSha256=$assetHash;metaSha256=$metaHash;directories=@($missingDirs)
            documents=@($documents);changes=@($changes)
        }
        $json=ConvertTo-Json -InputObject $planInputs -Depth 8 -Compress
        $result.planSha256=Get-RefactorHash ($script:Utf8.GetBytes($json))
        if ($Preview) {
            $result.applied=$false
            $result.assetSha256=$assetHash
            $result.metaSha256=$metaHash
            $result.directories=@($missingDirs)
            $result.documents=@($documents)
            $result.changes=@($changes)
            return $result
        }
        if ($result.planSha256 -cne $Expect) { throw 'Asset refactor preview is stale. Preview the operation again.' }
    }
    try {
        foreach ($dir in $missingDirs) {
            $fullDir = [IO.Path]::Combine($Root, $dir)
            if ([IO.File]::Exists($fullDir)) { throw "Destination parent is a file: $dir" }
            if (![IO.Directory]::Exists($fullDir)) {
                [void][IO.Directory]::CreateDirectory($fullDir)
                $createdDirs.Add($fullDir)
            }
        }
        if ($Expect -and ((Get-RefactorFileHash $fromFull) -cne $assetHash -or
                          (Get-RefactorFileHash ($fromFull+'.meta')) -cne $metaHash)) {
            throw 'Asset or metadata changed after refactor preview'
        }
        Move-AssetPair $fromFull $toFull $caseOnly
        $moved = $true
        foreach ($edit in $edits) {
            $targetFull = [IO.Path]::Combine($Root, $edit.NewRel)
            Write-AtomicFile $targetFull $edit.NewBytes $true $edit.OldHash
            $written.Add(@{ Path=$targetFull; OldBytes=$edit.OldBytes; NewHash=$edit.NewHash })
        }
        # Post-check the resulting project through the same verifier with fresh directory listings.
        $script:DirectoryCache.Clear()
        $newState = Get-ProjectState $Root
        if (!$newState.GuidByRel.ContainsKey($toRel) -or $newState.GuidByRel[$toRel] -cne $guid) { throw 'Refactor changed the asset GUID' }
        $newScan = Get-ProjectDocuments $Root $newState
        Assert-ReferenceIntegrity $Root $newScan
    } catch {
        $failure = $_
        $rollback=[Collections.Generic.List[string]]::new()
        foreach ($w in $written) {
            try { Write-AtomicFile $w.Path $w.OldBytes $true $w.NewHash } catch { $rollback.Add($_.Exception.Message) }
        }
        if ($moved) {
            try {
                Move-AssetPair $toFull $fromFull $caseOnly
            } catch { $rollback.Add($_.Exception.Message) }
        }
        for ($i = $createdDirs.Count - 1; $i -ge 0; $i--) {
            try { if (![IO.Directory]::EnumerateFileSystemEntries($createdDirs[$i]).GetEnumerator().MoveNext()) { [IO.Directory]::Delete($createdDirs[$i], $false) } } catch { }
        }
        if ($rollback.Count) { throw "$($failure.Exception.Message) Asset rollback incomplete. $($rollback -join ' | ')" }
        throw $failure
    }
    if ($Expect) { $result.applied=$true }
    return $result
}

$root = Resolve-ProjectRoot $Project
$name='BlackEngineAsset-'+(Get-RefactorHash ($script:Utf8.GetBytes($root.Normalize().ToUpperInvariant())))
$mutex=[Threading.Mutex]::new($false,$name)
$locked=$false
try {
    try { $locked=$mutex.WaitOne(2000) }
    catch [Threading.AbandonedMutexException] { $locked=$true }
    if (!$locked) { throw 'Another asset command is active in this project' }
    $result = switch ($Action) {
        'ensure' { Invoke-Ensure $root }
        'texture' { Set-TexturePolicy $root }
        'verify' { Invoke-Verify $root }
        'resolve' { Invoke-Resolve $root }
        'refs' { Invoke-Refs $root }
        'pin' { Invoke-Pin $root }
        'rename' { Invoke-Refactor $root 'rename' }
        'move' { Invoke-Refactor $root 'move' }
    }
} finally {
    if ($locked) { $mutex.ReleaseMutex() }
    $mutex.Dispose()
}
ConvertTo-Json -InputObject $result -Depth 8 -Compress
