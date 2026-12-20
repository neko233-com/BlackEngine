#requires -Version 7.5
# Validate and summarize a project .gltf/.glb asset with the official wang-gltf tool, then ensure GUID sidecars.
param(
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

function Get-GltfTool {
    $engine = Split-Path -Parent $PSScriptRoot
    $binDir = [IO.Path]::Combine($engine, 'build', 'gltf-inspect')
    $bin = [IO.Path]::Combine($binDir, (Get-BeExecutableName 'blackengine'))
    $sources = [Collections.Generic.List[IO.FileInfo]]::new()
    $sources.Add((Get-Item -LiteralPath ([IO.Path]::Combine($engine, 'src', 'tools', 'GltfInspect.wang')) -Force))
    $pkg = [IO.Path]::Combine($engine, 'packages', 'wang-gltf', 'src')
    if (![IO.Directory]::Exists($pkg)) { throw 'Missing vendored wang-gltf package' }
    foreach ($file in [IO.Directory]::EnumerateFiles($pkg, '*.wang', [IO.SearchOption]::AllDirectories)) {
        $sources.Add((Get-Item -LiteralPath $file -Force))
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
            $stage = [IO.Path]::Combine($lease.FullName, 'gltf-inspect')
            Push-Location -LiteralPath $engine
            try {
                Invoke-BeProcess (Get-Wang) @(
                    'build-bin', 'src/tools/GltfInspect.wang', '--backend', 'native', '--no-plugins', '-o', $stage
                ) 300 | Out-Null
            } finally { Pop-Location }
            $built = [IO.Path]::Combine($stage, (Get-BeExecutableName 'blackengine'))
            if (![IO.File]::Exists($built)) { throw 'glTF inspector build produced no executable' }
            if ([IO.File]::Exists($binDir)) { $dirItem = Get-Item -LiteralPath $binDir -Force }
            else { $dirItem = Get-Item -LiteralPath ([IO.Directory]::CreateDirectory($binDir).FullName) -Force }
            if (!$dirItem.PSIsContainer -or ($dirItem.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Invalid glTF tool cache' }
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

$root = [IO.Path]::GetFullPath($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Project))
$root = [IO.Path]::TrimEndingDirectorySeparator($root)
if (![IO.Directory]::Exists($root)) { throw 'Expected a project directory' }
Assert-NoLinks $root 'project root'
if (![IO.File]::Exists([IO.Path]::Combine($root, 'blackengine.project.json'))) { throw 'Missing blackengine.project.json' }

$rel = $Asset.Replace('\', '/')
if (!$rel.StartsWith('assets/', [StringComparison]::Ordinal)) { throw 'glTF asset must be under assets/' }
foreach ($part in $rel.Split('/')) {
    if (!$part -or $part -eq '.' -or $part -eq '..' -or $part.EndsWith('~', [StringComparison]::Ordinal)) {
        throw "Invalid asset path: $rel"
    }
}
if (!$rel.EndsWith('.gltf', [StringComparison]::OrdinalIgnoreCase) -and !$rel.EndsWith('.glb', [StringComparison]::OrdinalIgnoreCase)) {
    throw 'Expected a .gltf or .glb asset'
}
$inputFull = [IO.Path]::Combine($root, $rel)
if (![IO.File]::Exists($inputFull)) { throw "glTF asset not found: $rel" }
$inputItem = Get-Item -LiteralPath $inputFull -Force
if ($inputItem.PSIsContainer -or ($inputItem.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Linked or invalid gltf asset: $rel" }
if ($inputItem.Length -gt 64MB) { throw 'glTF asset exceeds 64 MiB' }
Assert-NoLinks (Split-Path -Parent $inputFull) 'asset directory'

$tool = Get-GltfTool
$lines = Invoke-BeProcess $tool @($inputFull) 60
$jsonLine = (@($lines) -join "`n")
$match = [regex]::Match($jsonLine, '(?m)^\{"format":"blackengine\.gltf-inspect/1".*\}\s*$')
if (!$match.Success) { throw "Unexpected glTF inspector output: $jsonLine" }
$summary = $match.Value.Trim() | ConvertFrom-Json -DateKind String
if (!$summary.ok) { throw 'glTF inspector rejected the asset' }

$null = @(& "$PSScriptRoot/asset-guid.ps1" -Action ensure -Project $root)
$meta = Get-Content -LiteralPath ($inputFull + '.meta') -Raw | ConvertFrom-Json -DateKind String
$result = [ordered]@{
    format = 'blackengine.gltf/1'
    action = 'inspect'
    asset = $rel
    guid = $meta.guid
    bytes = $inputItem.Length
    sha256 = (Get-FileHash -LiteralPath $inputFull -Algorithm SHA256).Hash.ToLowerInvariant()
    container = $summary.container
    version = $summary.version
    generator = $summary.generator
    scene = $summary.scene
    scenes = $summary.scenes
    nodes = $summary.nodes
    meshes = $summary.meshes
    primitives = $summary.primitives
    vertices = $summary.vertices
    triangles = $summary.triangles
    materials = $summary.materials
    textures = $summary.textures
    images = $summary.images
    samplers = $summary.samplers
    animations = $summary.animations
    skins = $summary.skins
    cameras = $summary.cameras
    accessors = $summary.accessors
    buffers = $summary.buffers
}
ConvertTo-Json -InputObject $result -Compress