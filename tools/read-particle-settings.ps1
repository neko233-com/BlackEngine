#requires -Version 7.5
param([Parameter(Mandatory)][string]$Project,[switch]$Sprites,[ref]$Digest)
$ErrorActionPreference='Stop'
$assets=Get-Item -LiteralPath "$Project/assets" -Force
if (!$assets.PSIsContainer -or $assets.Attributes -band [IO.FileAttributes]::ReparsePoint) {
    throw 'Expected regular assets directory'
}
$file=Join-Path $assets.FullName 'particles.json'
if ($Digest) { $Digest.Value=$null }
if (![IO.Path]::Exists($file)) { return $null }
$item=Get-Item -LiteralPath $file -Force
if ($item.PSIsContainer -or $item.Attributes -band [IO.FileAttributes]::ReparsePoint -or $item.Length -notin 1..4096) {
    throw 'Expected regular assets/particles.json of 1..4096 bytes'
}
$stream=[IO.File]::Open($file,'Open','Read','Read')
try {
    if ($stream.Length -lt 1 -or $stream.Length -gt 4096) { throw 'Invalid particle file length' }
    $bytes=[byte[]]::new($stream.Length)
    $stream.ReadExactly($bytes,0,$bytes.Length)
} finally { $stream.Dispose() }
$doc=$null
try {
    $doc=[Text.Json.JsonDocument]::Parse([Text.UTF8Encoding]::new($false,$true).GetString($bytes),
        [Text.Json.JsonDocumentOptions]@{MaxDepth=2})
    $root=$doc.RootElement
    $limits=[ordered]@{seed=@(1,2147483646);count=@(1,4096);life=@(1,3600);interval=@(1,3600);
        x=@(-1000000,1000000);y=@(-1000000,1000000);z=@(-1000000,1000000)}
    $fields=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($key in (@('format','enabled','canvas','rgb')+@($limits.Keys))) { [void]$fields.Add($key) }
    foreach ($p in $root.EnumerateObject()) {
        if (!$fields.Remove($p.Name)) { throw "Unexpected or duplicate particle setting: $($p.Name)" }
    }
    if ($fields.Count) { throw "Missing particle setting: $($fields -join ', ')" }
    if (![string]::Equals($root.GetProperty('format').GetString(),'blackengine.particles/1',[StringComparison]::Ordinal)) {
        throw 'Unsupported particle format'
    }
    $rgb=$root.GetProperty('rgb').GetString()
    if ($rgb -cnotmatch '\A[0-9a-fA-F]{6}\z') { throw 'Expected six hex digits for rgb' }
    $settings=[ordered]@{
        enabled=$root.GetProperty('enabled').GetBoolean()
        canvas=$root.GetProperty('canvas').GetBoolean()
        rgb=[Convert]::ToInt32($rgb,16)
    }
    if ($Sprites -and !$settings.canvas) { throw '2D particles must use Canvas' }
    foreach ($key in $limits.Keys) {
        $n=$root.GetProperty($key).GetInt32()
        if ($n -lt $limits[$key][0] -or $n -gt $limits[$key][1]) { throw "Out of range: $key" }
        $settings[$key]=$n
    }
    if ($Digest) { $Digest.Value=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes)) }
    return $settings
} catch { throw "Invalid assets/particles.json: $($_.Exception.Message)" }
finally { if ($doc) { $doc.Dispose() } }
