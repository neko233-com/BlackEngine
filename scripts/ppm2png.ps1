# Convert P3 (ASCII) or P6 (binary) PPM written by the engine into PNG.
# Pure .NET DeflateStream + CRC32, no System.Drawing or external tools.
param(
    [Parameter(Mandatory = $true)][string]$In,
    [string]$Out
)

$ErrorActionPreference = "Stop"
$inPath = (Resolve-Path -LiteralPath $In).Path
if (-not $Out) { $Out = [IO.Path]::ChangeExtension($inPath, ".png") }
$raw = [IO.File]::ReadAllBytes($inPath)
$ascii = [Text.Encoding]::ASCII.GetString($raw)

$tokens = New-Object 'System.Collections.Generic.List[string]'
$i = 0
while ($tokens.Count -lt 4 -and $i -lt $raw.Length) {
    while ($i -lt $raw.Length -and $raw[$i] -le 32) { $i++ }
    if ($i -ge $raw.Length) { break }
    $start = $i
    while ($i -lt $raw.Length -and $raw[$i] -gt 32) { $i++ }
    $tokens.Add($ascii.Substring($start, $i - $start))
}
if ($tokens.Count -ne 4 -or ($tokens[0] -cne 'P3' -and $tokens[0] -cne 'P6') -or $tokens[3] -ne '255') {
    throw "Unsupported PPM: $inPath"
}
$w = [int]$tokens[1]; $h = [int]$tokens[2]
if ($w -lt 1 -or $h -lt 1 -or $w -gt 16384 -or $h -gt 16384) { throw 'PPM dimensions out of range' }
$rgb = [byte[]]::new($w * $h * 3)
if ($tokens[0] -ceq 'P6') {
    if ($i -lt $raw.Length -and $raw[$i] -le 32) { $i++ }
    $need = $rgb.Length
    if ($raw.Length - $i -ne $need) { throw "Truncated P6 PPM: $inPath" }
    [Array]::Copy($raw, $i, $rgb, 0, $need)
} else {
    $parts = $ascii.Substring($i) -split "\s+" | Where-Object { $_ -ne "" }
    if ($parts.Count -lt $rgb.Length) { throw "Truncated P3 PPM: $inPath" }
    for ($k = 0; $k -lt $rgb.Length; $k++) { $rgb[$k] = [byte][int]$parts[$k] }
}

function Write-U32BE([IO.Stream]$s, [uint32]$v) {
    $s.WriteByte([byte](($v -shr 24) -band 255))
    $s.WriteByte([byte](($v -shr 16) -band 255))
    $s.WriteByte([byte](($v -shr 8) -band 255))
    $s.WriteByte([byte]($v -band 255))
}
function Crc32([byte[]]$data, [int]$len) {
    [uint64]$crc = 4294967295
    for ($k = 0; $k -lt $len; $k++) {
        $crc = $crc -bxor [uint64]$data[$k]
        for ($b = 0; $b -lt 8; $b++) {
            if (($crc -band 1) -ne 0) { $crc = (($crc -shr 1) -bxor [uint64]3988292384) -band 4294967295 }
            else { $crc = $crc -shr 1 }
        }
    }
    return [uint32]($crc -bxor 4294967295)
}
function Write-U32BEValue([byte[]]$dst, [int]$off, [uint64]$v) {
    $dst[$off] = [byte](($v -shr 24) -band 255)
    $dst[$off + 1] = [byte](($v -shr 16) -band 255)
    $dst[$off + 2] = [byte](($v -shr 8) -band 255)
    $dst[$off + 3] = [byte]($v -band 255)
}
function Adler32([byte[]]$data) {
    [uint64]$a = 1; [uint64]$b = 0
    for ($k = 0; $k -lt $data.Length; $k++) {
        $a = ($a + [uint64]$data[$k]) % 65521
        $b = ($b + $a) % 65521
    }
    return (($b -shl 16) -bor $a)
}
function Write-Chunk([IO.Stream]$s, [string]$type, [byte[]]$data, [int]$len) {
    $bytes = [Text.Encoding]::ASCII.GetBytes($type)
    Write-U32BE $s ([uint32]$len)
    $s.Write($bytes, 0, 4)
    $s.Write($data, 0, $len)
    $body = [byte[]]::new($len + 4)
    [Array]::Copy($bytes, 0, $body, 0, 4)
    [Array]::Copy($data, 0, $body, 4, $len)
    Write-U32BE $s (Crc32 $body ($len + 4))
}

$scan = [IO.MemoryStream]::new()
for ($y = 0; $y -lt $h; $y++) {
    $scan.WriteByte(0)
    $scan.Write($rgb, $y * $w * 3, $w * 3)
}
$compressed = [IO.MemoryStream]::new()
$deflate = [IO.Compression.DeflateStream]::new($compressed, [IO.Compression.CompressionLevel]::Optimal, $true)
$rawScan = $scan.ToArray()
$deflate.Write($rawScan, 0, $rawScan.Length)
$deflate.Dispose()
$deflateData = $compressed.ToArray()
$scan.Dispose(); $compressed.Dispose()
$idat = [byte[]]::new($deflateData.Length + 6)
$idat[0] = 120; $idat[1] = 1
[Array]::Copy($deflateData, 0, $idat, 2, $deflateData.Length)
Write-U32BEValue $idat ($idat.Length - 4) (Adler32 $rawScan)

$ihdr = [byte[]]::new(13)
[Array]::Copy([BitConverter]::GetBytes([uint32]$w), 0, $ihdr, 0, 4)
[Array]::Copy([BitConverter]::GetBytes([uint32]$h), 0, $ihdr, 4, 4)
$ihdr[8] = 8; $ihdr[9] = 2; $ihdr[10] = 0; $ihdr[11] = 0; $ihdr[12] = 0
if ([BitConverter]::IsLittleEndian) {
    [Array]::Reverse($ihdr, 0, 4); [Array]::Reverse($ihdr, 4, 4)
}

$pngStream = [IO.File]::Open($Out, [IO.FileMode]::Create)
try {
    $pngStream.Write([byte[]](137, 80, 78, 71, 13, 10, 26, 10), 0, 8)
    Write-Chunk $pngStream 'IHDR' $ihdr 13
    Write-Chunk $pngStream 'IDAT' $idat $idat.Length
    Write-Chunk $pngStream 'IEND' ([byte[]]::new(0)) 0
} finally { $pngStream.Dispose() }
$mb = [math]::Round((Get-Item -LiteralPath $Out).Length / 1MB, 4)
if ($mb -lt 0.0001) { $mb = 0.0001 }
"ppm2png: $w x $h -> $Out  $mb MB"
