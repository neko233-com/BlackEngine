#requires -Version 7.5
param([Parameter(Mandatory)][string]$Project,[ref]$Digest)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
if ($Digest) { $Digest.Value=$null }
$assets=Get-Item -LiteralPath "$Project/assets" -Force
if (!$assets.PSIsContainer -or $assets.Attributes -band [IO.FileAttributes]::ReparsePoint) {
    throw 'Expected regular assets directory for post processing'
}
$file=Join-Path $assets.FullName 'post.json'
if (![IO.Path]::Exists($file)) { return $null }
$item=Get-Item -LiteralPath $file -Force
if ($item.PSIsContainer -or $item.Attributes -band [IO.FileAttributes]::ReparsePoint -or $item.LinkType) {
    throw 'Expected regular assets/post.json'
}
$stream=[IO.File]::Open($file,'Open','Read','Read')
try {
    if ($stream.Length -lt 1 -or $stream.Length -gt 4096) { throw 'Expected assets/post.json of 1..4096 bytes' }
    $bytes=[byte[]]::new($stream.Length)
    $stream.ReadExactly($bytes,0,$bytes.Length)
} finally { $stream.Dispose() }
foreach ($byte in $bytes) {
    if ($byte -gt 127 -or $byte -eq 92) { throw 'Expected ASCII post.json without escapes or BOM' }
}
$limits=[ordered]@{brightness=-128,128;contrast=0,512;saturation=0,256;vignette_strength=0,256;
    vignette_radius=0,256;bloom_threshold=0,255;bloom_strength=0,256}
$fields=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
foreach ($key in (@('format','enabled','tonemap')+@($limits.Keys))) { [void]$fields.Add($key) }
$doc=$null
try {
    $doc=[Text.Json.JsonDocument]::Parse([Text.Encoding]::ASCII.GetString($bytes),[Text.Json.JsonDocumentOptions]@{MaxDepth=2})
    $root=$doc.RootElement
    foreach ($p in $root.EnumerateObject()) {
        if (!$fields.Remove($p.Name)) { throw 'Unknown or duplicate field' }
    }
    if ($fields.Count) { throw "Missing field: $($fields -join ', ')" }
    if (![string]::Equals($root.GetProperty('format').GetString(),'be.post/1',[StringComparison]::Ordinal)) {
        throw 'Unsupported post volume format'
    }
    $values=[ordered]@{format='be.post/1';enabled=$root.GetProperty('enabled').GetBoolean();
        tonemap=$root.GetProperty('tonemap').GetBoolean()}
    foreach ($key in $limits.Keys) {
        $value=$root.GetProperty($key).GetInt32()
        if ($value -lt $limits[$key][0] -or $value -gt $limits[$key][1]) { throw "$key out of range" }
        $values[$key]=$value
    }
    if ($Digest) { $Digest.Value=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes)) }
    return $values
} catch { throw "Invalid assets/post.json: $($_.Exception.Message)" }
finally { if ($doc) { $doc.Dispose() } }
