#requires -Version 7.7
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('^\d+\.\d+\.\d+$')][string]$Version,
    [Parameter(Mandatory)][string]$Windows,
    [Parameter(Mandatory)][string]$Mac,
    [Parameter(Mandatory)][string]$Out
)
$ErrorActionPreference='Stop'

function Get-ReleaseFile([string]$Path) {
    $file=Get-Item -LiteralPath $Path -Force
    if ($file.PSIsContainer -or $file.LinkType -or
        ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $file.Length -eq 0) {
        throw "Expected a regular release file: $Path"
    }
    $file
}

function Test-HostArtifacts([string]$Folder,[string]$Target,[string]$SumName,[string[]]$Names) {
    $manifest=Get-ReleaseFile (Join-Path $Folder $SumName)
    if ($manifest.Length -gt 4096) { throw "Oversized checksum manifest: $SumName" }
    $checksums=[Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
    foreach($line in [IO.File]::ReadAllLines($manifest.FullName)) {
        if ($line -cnotmatch '^([0-9a-fA-F]{64})  ([a-z0-9.-]+)$' -or
            $Matches[2] -cnotin $Names -or !$checksums.TryAdd($Matches[2],$Matches[1].ToLowerInvariant())) {
            throw "Unexpected checksum entry in $SumName"
        }
    }
    foreach ($name in $Names) {
        if (!$checksums.ContainsKey($name)) { throw "Missing checksum for $name" }
        $file=Get-ReleaseFile (Join-Path $Folder $name)
        $sha=(Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($sha -cne $checksums[$name]) { throw "Checksum mismatch for $name" }
        if ($file.Extension -ceq '.zip') {
            $zip=[IO.Compression.ZipFile]::OpenRead($file.FullName)
            try {
                $stem=[IO.Path]::GetFileNameWithoutExtension($name)
                $entries=@($zip.Entries | Where-Object { $_.FullName -ceq "$stem/distribution.json" })
                if ($entries.Count -ne 1 -or $entries[0].Length -gt 1MB) {
                    throw "Missing or invalid distribution manifest in $name"
                }
                $reader=[IO.StreamReader]::new($entries[0].Open())
                try { $distribution=$reader.ReadToEnd() | ConvertFrom-Json -AsHashtable }
                finally { $reader.Dispose() }
                if ($distribution.schema -cne 'be.desktop-distribution/1' -or $distribution.release -cne $Version -or
                    $distribution.target -cne $Target -or $distribution.profile -cne 'Full') {
                    throw "Wrong version, platform or profile in $name"
                }
                if (!$distribution.ContainsKey('files') -or !$distribution.files.ContainsKey($distribution.launcher) -or
                    !$zip.GetEntry("$stem/$($distribution.launcher)")) { throw "Missing Editor launcher in $name" }
            } finally { $zip.Dispose() }
        } else {
            $stream=$file.OpenRead()
            try {
                $header=[byte[]]::new(8)
                if ($stream.Read($header,0,8) -ne 8 -or [Convert]::ToHexString($header) -cne 'D0CF11E0A1B11AE1') {
                    throw "Invalid Windows installer container: $name"
                }
            } finally { $stream.Dispose() }
        }
        [ordered]@{name=$name;sha256=$sha;bytes=$file.Length}
    }
}

$winStem="blackengine-$Version-windows-x64"
$macStem="blackengine-$Version-macos-arm64"
$files=@(
    Test-HostArtifacts $Windows 'windows-x64' 'SHA256SUMS.txt' @("$winStem.zip","$winStem.msi")
    Test-HostArtifacts $Mac 'macos-arm64' 'SHA256SUMS-macos-arm64.txt' @("$macStem.zip")
)
$receipt=[IO.Path]::GetFullPath($Out)
if (Test-Path -LiteralPath $receipt) { throw "Release checksum output already exists: $receipt" }
$rows=@($files | ForEach-Object { "$($_.sha256)  $($_.name)" })
$temp="$receipt.$([Guid]::NewGuid().ToString('N')).tmp"
try {
    [IO.File]::WriteAllLines($temp,$rows,[Text.Encoding]::ASCII)
    [IO.File]::Move($temp,$receipt)
} finally {
    if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) }
}
[ordered]@{ok=$true;version=$Version;files=$files;checksum=$receipt} | ConvertTo-Json -Depth 4 -Compress
