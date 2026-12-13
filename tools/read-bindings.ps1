#requires -Version 7.4
# Both hosts accept only sparse overrides of the canonical input ABI.
param([Parameter(Mandatory)][string]$Project, [Parameter(Mandatory)][string]$Name,
      [Parameter(Mandatory)][string]$Schema, [Parameter(Mandatory)][string[]]$Keys,
      [Parameter(Mandatory)][int[]]$Values)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=Get-Item -LiteralPath $Project -Force
if ($root -isnot [IO.DirectoryInfo] -or $root.LinkType) { throw 'Expected a real project directory' }

$options=[IO.EnumerationOptions]::new()
$options.AttributesToSkip=0
$options.IgnoreInaccessible=$false
$options.MatchCasing='CaseInsensitive'
$files=$root.GetFileSystemInfos($name,$options)
if (!$files.Length) { return $null }
$file=$files[0]
if ($files.Length -ne 1 -or $file.Name -cne $name -or $file -isnot [IO.FileInfo] -or
    ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $file.Length -gt 4096 -or
    (Get-Item -LiteralPath $file.FullName -Force).LinkType) {
    throw "Expected one regular $name (maximum 4096 bytes)"
}

$seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
try {
    $json=[Text.UTF8Encoding]::new($false,$true).GetString([IO.File]::ReadAllBytes($file.FullName))
    if ($json.StartsWith([char]0xfeff)) { $json=$json.Substring(1) }
    $doc=[Text.Json.JsonDocument]::Parse($json)
    try {
        foreach ($p in $doc.RootElement.EnumerateObject()) {
            if (!$seen.Add($p.Name)) { throw "Duplicate field: $($p.Name)" }
            if ($p.Name.Equals('format')) {
                if (![string]::Equals($p.Value.GetString(),$Schema,[StringComparison]::Ordinal)) { throw "Expected $Schema" }
                continue
            }
            $index=[Array]::IndexOf($keys,$p.Name)
            if ($index -lt 0) { throw "Unknown binding: $($p.Name)" }
            if ($p.Value.GetRawText() -cnotmatch '\A(?:0|[1-9][0-9]{0,2})\z' -or $p.Value.GetInt32() -gt 127) {
                throw "Expected integer 0..127 for $($p.Name)"
            }
            $values[$index]=$p.Value.GetInt32()
        }
        if (!$seen.Contains('format')) { throw 'Missing format' }
    } finally { $doc.Dispose() }
} catch { throw "Invalid $name : $_" }
return ,$values
