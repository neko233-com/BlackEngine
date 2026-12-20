#requires -Version 7.5
# Validate and summarize a project .gltf/.glb asset with the official wang-gltf tool, then ensure GUID sidecars.
param(
    [Parameter(Mandatory)][string]$Project,
    [Parameter(Mandatory)][string]$Asset
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/gltf-tool.ps1"

function Assert-NoLinks([string]$Path, [string]$Label) {
    $cursor = Get-Item -LiteralPath $Path -Force
    if (!$cursor.PSIsContainer) { $cursor = $cursor.Directory }
    while ($cursor) {
        if ($cursor.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Linked $Label path" }
        $cursor = $cursor.Parent
    }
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

$summary = Invoke-GltfInspect $inputFull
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