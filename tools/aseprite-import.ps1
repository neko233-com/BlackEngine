#requires -Version 7.5
# Convert a project .aseprite asset to an RGBA8 .png beside it and ensure GUID sidecars.
param(
    [Parameter(Mandatory)][string]$Project,
    [Parameter(Mandatory)][string]$Asset,
    [int]$Frame = 0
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

function Get-AsepriteTool {
    $engine = Split-Path -Parent $PSScriptRoot
    $binDir = [IO.Path]::Combine($engine, 'build', 'aseprite-import')
    $bin = [IO.Path]::Combine($binDir, (Get-BeExecutableName 'blackengine'))
    $sources = [Collections.Generic.List[IO.FileInfo]]::new()
    $sources.Add((Get-Item -LiteralPath ([IO.Path]::Combine($engine, 'src', 'tools', 'AsepriteImport.wang')) -Force))
    foreach ($dir in @(
        [IO.Path]::Combine($engine, 'packages', 'wang-aseprite', 'src'),
        [IO.Path]::Combine($engine, 'src', 'core'))) {
        if ([IO.Directory]::Exists($dir)) {
            foreach ($file in [IO.Directory]::EnumerateFiles($dir, '*.wang', [IO.SearchOption]::AllDirectories)) {
                $sources.Add((Get-Item -LiteralPath $file -Force))
            }
        }
    }
    $needsBuild = ![IO.File]::Exists($bin)
    if (!$needsBuild) {
        $stamp = [IO.File]::GetLastWriteTimeUtc($bin)
        foreach ($source in $sources) {
            if ($source.LastWriteTimeUtc -gt $stamp) { $needsBuild = $true; break }
        }
    }
    if ($needsBuild) {
        $lease = New-BeRunCache
        try {
            $stage = [IO.Path]::Combine($lease.FullName, 'aseprite-import')
            Push-Location -LiteralPath $engine
            try {
                Invoke-BeProcess (Get-Wang) @(
                    'build-bin', 'src/tools/AsepriteImport.wang', '--backend', 'native', '--no-plugins', '-o', $stage
                ) 300 | Out-Null
            } finally { Pop-Location }
            $built = [IO.Path]::Combine($stage, (Get-BeExecutableName 'blackengine'))
            if (![IO.File]::Exists($built)) { throw 'Aseprite importer build produced no executable' }
            if ([IO.File]::Exists($binDir)) { $dirItem = Get-Item -LiteralPath $binDir -Force }
            else { $dirItem = Get-Item -LiteralPath ([IO.Directory]::CreateDirectory($binDir).FullName) -Force }
            if (!$dirItem.PSIsContainer -or ($dirItem.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Invalid aseprite tool cache' }
            $tmp = $bin + '.tmp-' + [guid]::NewGuid().ToString('N')
            try {
                [IO.File]::Copy($built, $tmp, $true)
                [IO.File]::Move($tmp, $bin, $true)
            } finally {
                if ([IO.File]::Exists($tmp)) { try { [IO.File]::Delete($tmp) } catch { } }
            }
        } finally { Close-BeRunCache $lease }
    }
    return $bin
}

if ($Frame -lt 0) { throw 'Frame must be zero or positive' }
$root = [IO.Path]::GetFullPath($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Project))
$root = [IO.Path]::TrimEndingDirectorySeparator($root)
if (![IO.Directory]::Exists($root)) { throw 'Expected a project directory' }
Assert-NoLinks $root 'project root'
if (![IO.File]::Exists([IO.Path]::Combine($root, 'blackengine.project.json'))) { throw 'Missing blackengine.project.json' }

$rel = $Asset.Replace('\', '/')
if (!$rel.StartsWith('assets/', [StringComparison]::Ordinal)) { throw 'Aseprite asset must be under assets/' }
foreach ($part in $rel.Split('/')) {
    if (!$part -or $part -eq '.' -or $part -eq '..' -or $part.EndsWith('~', [StringComparison]::Ordinal)) {
        throw "Invalid asset path: $rel"
    }
}
if (!$rel.EndsWith('.aseprite', [StringComparison]::OrdinalIgnoreCase)) { throw 'Expected a .aseprite asset' }
$inputFull = [IO.Path]::Combine($root, $rel)
if (![IO.File]::Exists($inputFull)) { throw "Aseprite asset not found: $rel" }
$inputItem = Get-Item -LiteralPath $inputFull -Force
if ($inputItem.PSIsContainer -or ($inputItem.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Linked or invalid aseprite asset: $rel" }
if ($inputItem.Length -gt 64MB) { throw 'Aseprite asset exceeds 64 MiB' }
Assert-NoLinks (Split-Path -Parent $inputFull) 'asset directory'

$outRel = $rel.Substring(0, $rel.Length - '.aseprite'.Length) + '.png'
$outFull = [IO.Path]::Combine($root, $outRel)
if ([IO.File]::Exists($outFull)) {
    $existing = Get-Item -LiteralPath $outFull -Force
    if ($existing.PSIsContainer -or ($existing.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Linked or invalid output asset: $outRel" }
}
$outDir = Split-Path -Parent $outFull
Assert-NoLinks $outDir 'asset directory'

$tool = Get-AsepriteTool
$tmp = [IO.Path]::Combine($outDir, '.' + [IO.Path]::GetFileName($outFull) + '.be-tmp-' + [guid]::NewGuid().ToString('N'))
try {
    $lines = Invoke-BeProcess $tool @($inputFull, $tmp, [string]$Frame) 60
    $okLine = (@($lines) -join "`n").Trim()
    if (!(Test-Path -LiteralPath $tmp -PathType Leaf)) { throw 'Aseprite import produced no PNG' }
    if ($okLine -notmatch '\AOK (\d+)x(\d+) frames=(\d+) layers=(\d+)\z') { throw "Unexpected aseprite importer output: $okLine" }
    $width = [int]$Matches[1]; $height = [int]$Matches[2]; $frames = [int]$Matches[3]; $layers = [int]$Matches[4]
    if ($width -lt 1 -or $height -lt 1 -or $frames -lt 1) { throw 'Invalid aseprite dimensions' }
    [IO.File]::Move($tmp, $outFull, $true)
} finally {
    if ([IO.File]::Exists($tmp)) { try { [IO.File]::Delete($tmp) } catch { } }
}

$null = @(& "$PSScriptRoot/asset-guid.ps1" -Action ensure -Project $root)
$meta = Get-Content -LiteralPath ($outFull + '.meta') -Raw | ConvertFrom-Json -DateKind String
$bytes = (Get-Item -LiteralPath $outFull -Force).Length
$result = [ordered]@{
    format = 'blackengine.aseprite/1'
    action = 'import'
    asset = $rel
    output = $outRel
    frame = $Frame
    width = $width
    height = $height
    frames = $frames
    layers = $layers
    bytes = $bytes
    sha256 = (Get-FileHash -LiteralPath $outFull -Algorithm SHA256).Hash.ToLowerInvariant()
    guid = $meta.guid
}
ConvertTo-Json -InputObject $result -Compress