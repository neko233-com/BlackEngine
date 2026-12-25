#requires -Version 7.5
# Bounded binary IO bridge for the pure Wang remote build service.
# Wang policy decides what to read; this helper only hashes or returns hex chunks.
param(
    [Parameter(Mandatory)][ValidateSet('hash','chunk')][string]$Mode,
    [Parameter(Mandatory)][string]$Path,
    [long]$Offset = 0,
    [ValidateRange(1,8388608)][int]$Length = 4194304
)
$ErrorActionPreference = 'Stop'
$full = [IO.Path]::GetFullPath($Path)
if ($full.Contains('..') -or !(Test-Path -LiteralPath $full -PathType Leaf)) { throw 'Unsafe or missing artifact path' }
if ($Mode -ceq 'hash') {
    [ordered]@{ ok = $true; sha256 = (Get-FileHash -LiteralPath $full -Algorithm SHA256).Hash.ToLowerInvariant() } |
        ConvertTo-Json -Compress
    return
}
$stream = [IO.File]::OpenRead($full)
try {
    if ($Offset -lt 0 -or $Offset -ge $stream.Length) { throw 'Offset out of range' }
    $want = [int][Math]::Min([long]$Length, $stream.Length - $Offset)
    [void]$stream.Seek($Offset, [IO.SeekOrigin]::Begin)
    $buf = [byte[]]::new($want)
    $read = 0
    while ($read -lt $want) {
        $n = $stream.Read($buf, $read, $want - $read)
        if ($n -le 0) { throw 'Short artifact read' }
        $read += $n
    }
    [ordered]@{ ok = $true; length = $read; hex = [Convert]::ToHexString($buf) } | ConvertTo-Json -Compress
} finally { $stream.Dispose() }
