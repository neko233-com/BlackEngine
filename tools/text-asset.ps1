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
    $entry = 'src/tools/ObjInspect.wang'; $pkgName = 'wang-obj'
    if ($Kind -eq 'tiled') { $entry = 'src/tools/TiledInspect.wang'; $pkgName = 'wang-tiled' }
    $binDir = [IO.Path]::Combine($Engine, 'build', "$Kind-inspect")
    $bin = [IO.Path]::Combine($binDir, (Get-BeExecutableName 'blackengine'))
    $sources = [Collections.Generic.List[IO.FileInfo]]::new()
    $sources.Add((Get-Item -LiteralPath ([IO.Path]::Combine($Engine, $entry)) -Force))
    $pkg = [IO.Path]::Combine($Engine, 'packages', $pkgName, 'src')
    if (![IO.Directory]::Exists($pkg)) { throw "Missing vendored $pkgName package" }
    foreach ($file in [IO.Directory]::EnumerateFiles($pkg, '*.wang', [IO.SearchOption]::AllDirectories)) {
        $sources.Add((Get-Item -LiteralPath $file -Force))
    }
    $needsBuild = ![IO.File]::Exists($bin)
    if (!$needsBuild) {
        $stamp = [IO.File]::GetLastWriteTimeUtc($bin)
        foreach ($source in $sources) { if ($source.LastWriteTimeUtc -gt $stamp) { $needsBuild = $true; break } }
    }
    if ($needsBuild) {
        $lease = New-BeRunCache
        try {
            $stage = [IO.Path]::Combine($lease.FullName, "$Kind-inspect")
            Push-Location -LiteralPath $Engine
            try {
                Invoke-BeProcess (Get-Wang) @('build-bin', $entry, '--backend', 'native', '--no-plugins', '-o', $stage) 300 | Out-Null
            } finally { Pop-Location }
            $built = [IO.Path]::Combine($stage, (Get-BeExecutableName 'blackengine'))
            if (![IO.File]::Exists($built)) { throw "$Kind inspector build produced no executable" }
            if (![IO.Directory]::Exists($binDir)) { [void][IO.Directory]::CreateDirectory($binDir) }
            $dirItem = Get-Item -LiteralPath $binDir -Force
            if (!$dirItem.PSIsContainer -or ($dirItem.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Invalid inspector tool cache' }
            $tmp = $bin + '.tmp-' + [guid]::NewGuid().ToString('N')
            try { [IO.File]::Copy($built, $tmp, $true); [IO.File]::Move($tmp, $bin, $true) }
            finally { if ([IO.File]::Exists($tmp)) { try { [IO.File]::Delete($tmp) } catch { } } }
        } finally { Close-BeRunCache $lease }
    }
    return $bin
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
$expectedExt = '.obj'; if ($Kind -eq 'tiled') { $expectedExt = '.json' }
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
$result | ConvertTo-Json -Compress
