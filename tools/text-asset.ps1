#requires -Version 7.5
# Validate and summarize project .obj / Tiled .json assets with official Wang packages, then ensure GUID sidecars.
param(
    [Parameter(Mandatory)][ValidateSet('obj','tiled')][string]$Kind,
    [Parameter(Mandatory)][string]$Project,
    [Parameter(Mandatory)][string]$Asset
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"

function Assert-NoLinks([string]$Path, [string]$Label) {
    $cursor = Get-Item -LiteralPath $Path -Force
    if (!$cursor.PSIsContainer) { $cursor = $cursor.Directory }
    while ($cursor) {
        if ($cursor.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Linked $Label path" }
        $cursor = $cursor.Parent
    }
}
function Get-InspectTool([string]$Engine, [string]$Kind) {
    $entry = 'src/tools/ObjInspect.wang'
    if ($Kind -eq 'tiled') { $entry = 'src/tools/TiledInspect.wang' }
    $binDir = [IO.Path]::Combine($Engine, 'build', "$Kind-inspect")
    $built = Invoke-BeBuildBin -Wang (Get-Wang) -Entry (Join-Path $Engine $entry) -OutDir $binDir `
        -ExtraArgs @('--backend', 'native', '--no-plugins') -TimeoutSeconds 300 -Root $Engine
    return $built.Exe.FullName
}
function Invoke-Inspect([string]$Kind, [string]$Path) {
    $tool = Get-InspectTool (Split-Path -Parent $PSScriptRoot) $Kind
    $lines = Invoke-BeProcess $tool @($Path) 60
    $text = (@($lines) -join "`n")
    $pattern = '(?m)^\{"format":"blackengine\.' + $Kind + '-inspect/1".*\}\s*$'
    $match = [regex]::Match($text, $pattern)
    if (!$match.Success) { throw "Unexpected $Kind inspector output: $text" }
    $summary = $match.Value.Trim() | ConvertFrom-Json -DateKind String
    if (!$summary.ok) { throw "$Kind inspector rejected the asset" }
    return $summary
}

$root = [IO.Path]::GetFullPath($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Project))
$root = [IO.Path]::TrimEndingDirectorySeparator($root)
if (![IO.Directory]::Exists($root)) { throw 'Expected a project directory' }
Assert-NoLinks $root 'project root'
if (![IO.File]::Exists([IO.Path]::Combine($root, 'blackengine.project.json'))) { throw 'Missing blackengine.project.json' }
$rel = $Asset.Replace('\', '/')
if (!$rel.StartsWith('assets/', [StringComparison]::Ordinal)) { throw "$Kind asset must be under assets/" }
foreach ($part in $rel.Split('/')) {
    if (!$part -or $part -eq '.' -or $part -eq '..' -or $part.EndsWith('~', [StringComparison]::Ordinal)) { throw "Invalid asset path: $rel" }
}
$expectedExt = '.obj'
if ($Kind -eq 'tiled') {
    $expectedExt = '.json'
    if ($rel.EndsWith('.tmj', [StringComparison]::OrdinalIgnoreCase)) { $expectedExt = '.tmj' }
}
if (!$rel.EndsWith($expectedExt, [StringComparison]::OrdinalIgnoreCase)) { throw "Expected a $expectedExt asset" }
$inputFull = [IO.Path]::Combine($root, $rel)
if (![IO.File]::Exists($inputFull)) { throw "$Kind asset not found: $rel" }
$inputItem = Get-Item -LiteralPath $inputFull -Force
if ($inputItem.PSIsContainer -or ($inputItem.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Linked or invalid $Kind asset: $rel" }
if ($inputItem.Length -gt 64MB) { throw "$Kind asset exceeds 64 MiB" }
Assert-NoLinks (Split-Path -Parent $inputFull) 'asset directory'
$summary = Invoke-Inspect $Kind $inputFull
$null = @(& "$PSScriptRoot/asset-guid.ps1" -Action ensure -Project $root)
$meta = Get-Content -LiteralPath ($inputFull + '.meta') -Raw | ConvertFrom-Json -DateKind String
$result = [ordered]@{
    format = "blackengine.$Kind/1"; action = 'inspect'; asset = $rel; guid = $meta.guid
    bytes = $inputItem.Length; sha256 = (Get-FileHash -LiteralPath $inputFull -Algorithm SHA256).Hash.ToLowerInvariant()
    container = $summary.container
}
foreach ($prop in $summary.PSObject.Properties) { if ($prop.Name -notin @('format','ok','container')) { $result[$prop.Name] = $prop.Value } }
$result | ConvertTo-Json -Compress -Depth 10
