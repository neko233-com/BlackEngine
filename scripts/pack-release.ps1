#requires -Version 7.7
# Windows x64 public release: verified portable ZIP and optional-to-developer MSI.
[CmdletBinding()]
param(
    [string]$Version='',
    [string]$OutDir='',
    [switch]$Plan
)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
if (!$Version) {
    $toml=Get-Content -LiteralPath (Join-Path $root 'wang.toml') -Raw
    $Version=[regex]::Match($toml,'(?m)^version\s*=\s*"([^"]+)"').Groups[1].Value
}
if (!$Version) { throw 'version not found in wang.toml' }
. "$PSScriptRoot/windows-release.ps1"
$zip=Get-BeWindowsReleasePlan -Version $Version
$msi=Get-BeWindowsReleasePlan -Version $Version -Msi
$artifacts=@($zip.artifact,$msi.artifact)
if ($Plan) {
    [ordered]@{ok=$true;product='blackengine';version=$Version;target='windows-x64';formats=@('zip','msi')
        artifacts=$artifacts;checksum='SHA256SUMS.txt';install=$false} | ConvertTo-Json -Compress
    return
}
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') {
    throw 'Windows x64 public release packaging requires a Windows x64 host.'
}

# Compile and verify one identical Full payload before producing both formats.
& "$PSScriptRoot/pack.ps1" -Version $Version -Both | Out-Host
$dist=Join-Path $root 'dist'
$rows=[Collections.Generic.List[string]]::new()
foreach ($relative in $artifacts) {
    $path=Join-Path $root $relative
    if (!(Test-Path -LiteralPath $path -PathType Leaf)) { throw "Missing release artifact: $relative" }
    $item=Get-Item -LiteralPath $path -Force
    if ($item.LinkType -or $item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Linked release artifact: $relative" }
    $hash=(Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant()
    $rows.Add("$hash  $(Split-Path $relative -Leaf)")
}
$sum=Join-Path $dist 'SHA256SUMS.txt'
[IO.File]::WriteAllText($sum,($rows -join [Environment]::NewLine)+[Environment]::NewLine,[Text.Encoding]::ASCII)

if (!$OutDir) { $OutDir=Join-Path $root "build/release-artifacts/$Version-windows-x64-$([guid]::NewGuid().ToString('N'))" }
$destination=[IO.Path]::GetFullPath($OutDir,$root)
$relativeOutput=[IO.Path]::GetRelativePath($root,$destination).Replace('\','/')
if (!$relativeOutput.StartsWith('build/',[StringComparison]::OrdinalIgnoreCase)) {
    throw 'Release artifact output must be inside the ignored build/ tree.'
}
$cursor=$root
foreach ($segment in $relativeOutput.Split('/')) {
    if (!$segment) { continue }
    $cursor=Join-Path $cursor $segment
    if (Test-Path -LiteralPath $cursor) {
        $item=Get-Item -LiteralPath $cursor -Force
        if ($item.LinkType -or $item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
            throw "Linked release artifact path: $cursor"
        }
    }
}
if ([IO.Directory]::Exists($destination)) {
    $existing=@(Get-ChildItem -LiteralPath $destination -Force)
    if ($existing.Count) { throw "Release artifact output is not empty: $destination" }
} else { [void][IO.Directory]::CreateDirectory($destination) }
foreach ($relative in $artifacts) {
    Copy-Item -LiteralPath (Join-Path $root $relative) -Destination (Join-Path $destination (Split-Path $relative -Leaf))
}
Copy-Item -LiteralPath $sum -Destination (Join-Path $destination 'SHA256SUMS.txt')
[ordered]@{ok=$true;product='blackengine';version=$Version;target='windows-x64';artifacts=$artifacts
    checksum=(Join-Path $destination 'SHA256SUMS.txt');outDir=$destination} | ConvertTo-Json -Compress
