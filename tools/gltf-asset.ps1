#requires -Version 7.5
# Validate project models in Wang before creating GUID sidecars.
param(
    [Parameter(Mandatory)][string]$Project,
    [Parameter(Mandatory)][string]$Asset,
    [switch]$Skinned,
    [switch]$Mmd,
    [string]$Motion,
    [switch]$Textures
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
if ($Textures -and !$Mmd) { throw '--textures requires MMD' }
if ($Mmd) { $null=Get-MmdInputFile (Join-Path $root 'blackengine.project.json') 16384 }

$rel = $Asset.Replace('\', '/')
$label = if ($Mmd) { 'MMD' } else { 'glTF' }
if (!$rel.StartsWith('assets/', [StringComparison]::Ordinal)) { throw "$label asset must be under assets/" }
foreach ($part in $rel.Split('/')) {
    if (!$part -or $part -eq '.' -or $part -eq '..' -or $part.EndsWith('~', [StringComparison]::Ordinal) -or
        ($Mmd -and $part -match '[:*?<>|"]|[. ]$|[\p{Cc}]')) {
        throw "Invalid asset path: $rel"
    }
}
if ($Mmd) {
    if ($Skinned) { throw '--skinned requires a .glb asset' }
    if ([IO.Path]::GetExtension($rel) -notin '.pmx','.pmd') { throw 'Expected a .pmx or .pmd asset' }
} elseif (!$rel.EndsWith('.gltf', [StringComparison]::OrdinalIgnoreCase) -and !$rel.EndsWith('.glb', [StringComparison]::OrdinalIgnoreCase)) {
    throw 'Expected a .gltf or .glb asset'
}
$inputFull = [IO.Path]::Combine($root, $rel)
if (![IO.File]::Exists($inputFull)) { throw "$label asset not found: $rel" }
$inputItem = Get-Item -LiteralPath $inputFull -Force
if ($inputItem.PSIsContainer -or ($inputItem.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Linked or invalid $label asset: $rel" }
if ($inputItem.Length -gt 64MB) { throw "$label asset exceeds 64 MiB" }
Assert-NoLinks (Split-Path -Parent $inputFull) 'asset directory'

if ($Skinned -and !$rel.EndsWith('.glb', [StringComparison]::OrdinalIgnoreCase)) { throw '--skinned requires a .glb asset' }
if ($PSBoundParameters.ContainsKey('Motion') -and (!$Mmd -or !$Motion)) { throw '--motion requires MMD and an explicit project VMD asset' }
if ($Mmd) {
    $exactRoot=if ($Textures) { $root } else { '' }
    $null=Get-MmdInputFile $inputFull 64MB $exactRoot
    $motionPath=''
    if ($Motion) {
        $Motion=$Motion.Replace('\','/')
        if (!$Motion.StartsWith('assets/',[StringComparison]::Ordinal) -or [IO.Path]::GetExtension($Motion) -ne '.vmd') { throw 'Expected assets/ motion path ending in .vmd' }
        foreach ($part in $Motion.Split('/')) {
            if (!$part -or $part -in '.','..' -or $part -match '[:*?<>|"]|[~. ]$|[\p{Cc}]') { throw "Invalid motion path: $Motion" }
        }
        $motionPath=[IO.Path]::Combine($root,$Motion)
        $null=Get-MmdInputFile $motionPath 64MB $exactRoot
    }
    $summary = Invoke-MmdInspect $inputFull $motionPath -Textures:$Textures
    $inputItem=Get-MmdInputFile $inputFull 64MB $exactRoot
    if ($Motion) { $null=Get-MmdInputFile $motionPath 64MB $exactRoot }
    if ($summary.sha256 -ne (Get-FileHash -LiteralPath $inputFull -Algorithm SHA256).Hash -or
        ($Motion -and $summary.motionSha256 -ne (Get-FileHash -LiteralPath $motionPath -Algorithm SHA256).Hash)) {
        throw 'MMD input changed while inspecting the asset'
    }
} else {
    $summary = Invoke-GltfInspect $inputFull -Skinned:$Skinned
}
if (!$Mmd -and $summary.externalBuffers -gt 0) {
    if ($rel.EndsWith('.glb', [StringComparison]::OrdinalIgnoreCase)) { throw "GLB external buffers are not supported: $rel" }
    $text = [IO.File]::ReadAllText($inputFull, [Text.UTF8Encoding]::new($false, $true))
    $json = $text | ConvertFrom-Json -AsHashtable -Depth 64 -NoEnumerate -DateKind String
    $assetsRoot = [IO.Path]::GetFullPath([IO.Path]::Combine($root, 'assets')) + [IO.Path]::DirectorySeparatorChar
    $baseDir = Split-Path -Parent $inputFull
    $totalExternal = 0L
    $seenExternal = 0
    foreach ($buf in @($json.buffers)) {
        if ($buf -isnot [Collections.IDictionary] -or !$buf.Contains('uri')) { continue }
        $uri = $buf['uri']
        if ($uri -isnot [string] -or $uri -eq '' -or $uri.StartsWith('data:', [StringComparison]::Ordinal)) { continue }
        if ($uri.Contains('\') -or $uri.Contains(':') -or $uri.StartsWith('/')) { throw "Invalid glTF external buffer: $uri" }
        $segments = $uri.Split('/')
        foreach ($part in $segments) {
            if (!$part -or $part -eq '.' -or $part -eq '..' -or $part.EndsWith('~', [StringComparison]::Ordinal)) {
                throw "Invalid glTF external buffer: $uri"
            }
        }
        $targetFull = [IO.Path]::GetFullPath([IO.Path]::Combine($baseDir, ($segments -join [IO.Path]::DirectorySeparatorChar)))
        if (!$targetFull.StartsWith($assetsRoot, [StringComparison]::Ordinal)) { throw "glTF external buffer outside assets: $uri" }
        if (![IO.File]::Exists($targetFull)) { throw "glTF external buffer missing: $uri" }
        $targetItem = Get-Item -LiteralPath $targetFull -Force
        if ($targetItem.PSIsContainer -or ($targetItem.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Linked glTF external buffer: $uri" }
        Assert-NoLinks (Split-Path -Parent $targetFull) 'external buffer directory'
        $totalExternal += $targetItem.Length
        if ($targetItem.Length -gt 64MB -or $totalExternal -gt 64MB) { throw 'glTF external buffer budget exceeded' }
        $seenExternal++
    }
    if ($seenExternal -ne $summary.externalBuffers) { throw "glTF external buffer count mismatch: $rel" }
}
$null = @(& "$PSScriptRoot/asset-guid.ps1" -Action ensure -Project $root)
$meta = Get-Content -LiteralPath ($inputFull + '.meta') -Raw | ConvertFrom-Json -DateKind String
$result = [ordered]@{
    format = 'blackengine.gltf/1'
    action = 'inspect'
    asset = $rel
    guid = $meta.guid
    bytes = $inputItem.Length
    sha256 = if ($Mmd) { $summary.sha256 } else { (Get-FileHash -LiteralPath $inputFull -Algorithm SHA256).Hash.ToLowerInvariant() }
    container = $summary.container
}
if ($Mmd) {
    $result.format = 'blackengine.mmd/1'
    foreach ($key in 'previewOnly','sourceVertices','vertices','triangles','materials','textures','loadedTextures',
        'missingDiffuse','sdefVertices','qdefVertices','joints','drawsAt60Joints','fingerprint') {
        $result[$key] = $summary.$key
    }
    if ($Textures) {
        $result.diffuseMaps=@(foreach ($map in ($summary.diffuseMaps | Sort-Object slot)) {
            $assetPath=$rel.Substring(0,$rel.LastIndexOf('/')+1)+$map.relative
            $mapMeta=Get-Content -LiteralPath (Join-Path $root "$assetPath.meta") -Raw | ConvertFrom-Json -DateKind String
            [ordered]@{slot=$map.slot;asset=$assetPath;guid=$mapMeta.guid;sha256=$map.sha256;bytes=$map.bytes;width=$map.width;height=$map.height}
        })
    }
    if ($Motion) {
        $motionMeta=Get-Content -LiteralPath ($motionPath+'.meta') -Raw | ConvertFrom-Json -DateKind String
        $result.motion=[ordered]@{asset=$Motion;guid=$motionMeta.guid;sha256=$summary.motionSha256}
        foreach ($key in 'boneTracks','durationSeconds','poseSamples','ignoredMorphs','ignoredCameras','ignoredLights','ignoredShadows','ignoredIkFrames') {
            $result.motion[$key]=$summary.$key
        }
    }
    ConvertTo-Json -InputObject $result -Depth 5 -Compress
    return
}
$result += [ordered]@{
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
    externalBuffers = $summary.externalBuffers
}
if ($Skinned) {
    foreach ($key in 'skinned','joints','texturePixels','drawsAt60Joints','fingerprint','clips','clipsTruncated','sampledClips') {
        $result[$key] = $summary.$key
    }
}
ConvertTo-Json -InputObject $result -Depth 6 -Compress
