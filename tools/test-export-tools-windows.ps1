#requires -Version 7.5
# Cross-compile BlackEngine export tools (AtlasBuild, TexturePack) for Windows x86_64
# from macOS/Linux via Kiri and run them under Wine with deterministic fixtures.
param(
    [string]$Kiri = '',
    [string]$WangLinux = '',
    [string]$Image = '',
    [switch]$UseHostWang
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path -Parent $PSScriptRoot
$cross = Join-Path $PSScriptRoot 'cross-windows.ps1'

function Assert-True([bool]$Condition, [string]$Message) { if (!$Condition) { throw $Message } }
function Invoke-Cross([hashtable]$Params) {
    if ($Kiri) { $Params['Kiri'] = $Kiri }
    if ($WangLinux) { $Params['WangLinux'] = $WangLinux }
    if ($Image) { $Params['Image'] = $Image }
    if ($UseHostWang) { $Params['UseHostWang'] = $true }
    $raw = @(& $cross @Params)
    if ($raw.Count -ne 1) { throw "Expected one JSON line from cross-windows.ps1, got $($raw.Count): $($raw -join ' | ')" }
    return ($raw[0] | ConvertFrom-Json -DateKind String)
}
function Reset-Dir([string]$Path) {
    if (Test-Path -LiteralPath $Path) {
        $item = Get-Item -LiteralPath $Path
        if (!($item.Attributes -band [IO.FileAttributes]::Directory)) { throw "Fixture path is not a directory: $Path" }
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Refusing linked fixture directory: $Path" }
        Remove-Item -LiteralPath $Path -Recurse -Force
    }
    [void][IO.Directory]::CreateDirectory($Path)
}

$atlasRoot = Join-Path $root 'build/cross-windows/export-fixtures/atlas'
$atlasIn = Join-Path $atlasRoot 'in'
$atlasOut = Join-Path $atlasRoot 'out'
Reset-Dir $atlasRoot
[void][IO.Directory]::CreateDirectory($atlasIn)
Copy-Item -LiteralPath (Join-Path $root 'assets/branding/default/icon-16.png') -Destination (Join-Path $atlasIn 'a.png')
Copy-Item -LiteralPath (Join-Path $root 'assets/branding/default/icon-32.png') -Destination (Join-Path $atlasIn 'b.png')

$atlas = Invoke-Cross @{
    Entry = 'src/tools/AtlasBuild.wang'
    OutDir = 'build/cross-windows/atlas-build'
    RunArgs = @('--in', 'build/cross-windows/export-fixtures/atlas/in', '--out', 'build/cross-windows/export-fixtures/atlas/out',
        '--width', '64', '--height', '64', '--padding', '1', '--name', 'atlas')
    Run = $true
}
Assert-True ($atlas.ok -and $atlas.runExitCode -eq 0 -and $atlas.runOutput -match '"ok":true' -and
    $atlas.runOutput -match '"placed":2' -and $atlas.runOutput -match '"unplaced":0') "Windows AtlasBuild failed: $($atlas.runOutput)"
$atlasPng = Join-Path $atlasOut 'atlas_0.png'
$atlasText = Join-Path $atlasOut 'atlas.atlas'
$atlasJson = Join-Path $atlasOut 'atlas.json'
foreach ($f in $atlasPng, $atlasText, $atlasJson) { Assert-True (Test-Path -LiteralPath $f -PathType Leaf) "Atlas output missing: $f" }
$pngBytes = [IO.File]::ReadAllBytes($atlasPng)
Assert-True ($pngBytes.Length -gt 8 -and ($pngBytes[0..7] -join ',') -ceq '137,80,78,71,13,10,26,10') 'Atlas PNG signature invalid'
$atlasMeta = Get-Content -LiteralPath $atlasJson -Raw
Assert-True ($atlasMeta -match '"pageWidth":64' -and $atlasMeta -match '"pageHeight":64' -and $atlasMeta -match '"pageCount":1') "Wrong atlas.json: $atlasMeta"
$atlasBounds = Get-Content -LiteralPath $atlasText -Raw
Assert-True ($atlasBounds -match 'bounds: 0,0,32,32' -and $atlasBounds -match 'bounds: 33,0,16,16') "Wrong atlas.atlas: $atlasBounds"

$texRoot = Join-Path $root 'build/cross-windows/export-fixtures/texture'
Reset-Dir $texRoot
$bgra = [byte[]]::new(64)
for ($i = 0; $i -lt 16; $i++) {
    $bgra[$i * 4] = 10
    $bgra[$i * 4 + 1] = 20
    $bgra[$i * 4 + 2] = 30
    $bgra[$i * 4 + 3] = 255
}
[IO.File]::WriteAllBytes((Join-Path $texRoot 'input.bgra'), $bgra)

$tex = Invoke-Cross @{
    Entry = 'src/tools/TexturePack.wang'
    OutDir = 'build/cross-windows/texture-pack'
    WorkingDir = 'build/cross-windows/export-fixtures/texture'
    RunArgs = @('astc', '4', '4')
    Run = $true
}
Assert-True ($tex.ok -and $tex.runExitCode -eq 0 -and $tex.runOutput -match '"ok":true' -and
    $tex.runOutput -match '"format":"astc"' -and $tex.runOutput -match '"bytes":152' -and
    $tex.runOutput -match '"levels":3') "Windows TexturePack failed: $($tex.runOutput)"
$ktx = Join-Path $texRoot 'result.ktx'
Assert-True (Test-Path -LiteralPath $ktx -PathType Leaf) 'TexturePack result.ktx missing'
$ktxBytes = [IO.File]::ReadAllBytes($ktx)
Assert-True ($ktxBytes.Length -eq 152) "Wrong KTX size: $($ktxBytes.Length)"
$ktxSha = (Get-FileHash -LiteralPath $ktx -Algorithm SHA256).Hash.ToLowerInvariant()
Assert-True ($ktxSha -ceq 'e2ba2882dada8e2d3ac2770935a7e3928f94d36c7ef1c8f9d0d60b949f872a6c') "Wrong KTX digest: $ktxSha"

[ordered]@{
    format = 'blackengine.export-tools-windows/1'
    ok = $true
    target = 'x86_64-pc-windows-msvc'
    atlasExeBytes = $atlas.exeBytes
    atlasPngBytes = $pngBytes.Length
    atlasMetaBytes = ([IO.FileInfo]::new($atlasJson)).Length
    atlasTextBytes = ([IO.FileInfo]::new($atlasText)).Length
    textureExeBytes = $tex.exeBytes
    textureKtxBytes = $ktxBytes.Length
    textureSha256 = $ktxSha
} | ConvertTo-Json -Compress