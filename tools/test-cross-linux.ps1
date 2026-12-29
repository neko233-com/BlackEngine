#requires -Version 7.5
# One-command Linux x86_64 cross-compilation regression suite (Kiri + gcc).
param(
    [string]$Kiri = '',
    [string]$WangLinux = '',
    [string]$Image = 'blackengine-kiri-linux:local'
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path -Parent $PSScriptRoot
$cross = Join-Path $PSScriptRoot 'cross-linux.ps1'

function Assert-True([bool]$Condition, [string]$Message) { if (!$Condition) { throw $Message } }
function Write-Utf8([string]$Path, [string]$Text) {
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Path))
    [IO.File]::WriteAllText($Path, $Text, [Text.UTF8Encoding]::new($false))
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
function Invoke-Cross([hashtable]$Params) {
    if ($Kiri) { $Params['Kiri'] = $Kiri }
    if ($WangLinux) { $Params['WangLinux'] = $WangLinux }
    if ($Image) { $Params['Image'] = $Image }
    $raw = @(& $cross @Params)
    if ($raw.Count -ne 1) { throw "Expected one JSON line from cross-linux.ps1, got $($raw.Count): $($raw -join ' | ')" }
    return ($raw[0] | ConvertFrom-Json -DateKind String)
}
function Get-FixtureHex {
    $source = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'test-aseprite-import.ps1') -Raw
    $m = [regex]::Match($source, '(?m)^\$hex = ''([0-9a-f]+)''')
    if (!$m.Success) { throw 'Could not read fixture hex from tools/test-aseprite-import.ps1' }
    return $m.Groups[1].Value
}

$versionLine = Get-Content -LiteralPath (Join-Path $root 'src/main.wang') -Raw | Select-String -Pattern 'const VERSION: string = "([^"]+)"'
Assert-True ($null -ne $versionLine -and $versionLine.Matches.Count -eq 1) 'Could not read VERSION from src/main.wang'
$version = $versionLine.Matches[0].Groups[1].Value

$smoke = Invoke-Cross @{ Entry = 'scripts/kiri/windows-smoke.wang'; OutDir = 'build/cross-linux/smoke'; Run = $true }
Assert-True ($smoke.ok -and $smoke.runExitCode -eq 0 -and $smoke.runOutput -match 'kiri-wine-ok total = 45') "Linux smoke failed: $($smoke | ConvertTo-Json -Compress)"

$main = Invoke-Cross @{ Entry = 'src/main.wang'; OutDir = 'build/cross-linux/blackengine'; Run = $true; RunArgs = @('version') }
Assert-True ($main.ok -and $main.runExitCode -eq 0 -and $main.runOutput -match [regex]::Escape("blackengine $version")) "Linux engine main failed: $($main | ConvertTo-Json -Compress)"

$aseRoot = Join-Path $root 'build/cross-linux/aseprite-fixture'
Reset-Dir $aseRoot
Write-Utf8 (Join-Path $aseRoot 'blackengine.project.json') '{"format":"blackengine.project/1","name":"aseprite-cross-linux-test"}'
$hex = Get-FixtureHex
Assert-True ($hex.Length -eq 478) "Unexpected fixture hex length: $($hex.Length)"
[void][IO.Directory]::CreateDirectory((Join-Path $aseRoot 'assets/art'))
[IO.File]::WriteAllBytes((Join-Path $aseRoot 'assets/art/hero.aseprite'), [Convert]::FromHexString($hex))
$aseRel = 'build/cross-linux/aseprite-fixture/assets/art/hero.aseprite'
$pngRel = 'build/cross-linux/aseprite-fixture/assets/art/hero.png'
$pngFull = Join-Path $root $pngRel
$ase = Invoke-Cross @{ Entry = 'src/tools/AsepriteImport.wang'; OutDir = 'build/cross-linux/aseprite-import';
    Run = $true; RunArgs = @($aseRel, $pngRel) }
Assert-True ($ase.ok -and $ase.runExitCode -eq 0 -and $ase.runOutput -match 'OK 2x2 frames=1 layers=1') "Linux Aseprite import failed: $($ase.runOutput)"
$pngBytes = [IO.File]::ReadAllBytes($pngFull)
$pngSha = (Get-FileHash -LiteralPath $pngFull -Algorithm SHA256).Hash.ToLowerInvariant()
Assert-True ($pngBytes.Length -eq 86 -and $pngSha -ceq '4ff93496d8ef27655f236281bf9c254b707f054505a6a477feb9650c79ecb723') "Wrong Linux PNG: bytes=$($pngBytes.Length) sha=$pngSha"
$bad = Invoke-Cross @{ Entry = 'src/tools/AsepriteImport.wang'; OutDir = 'build/cross-linux/aseprite-import'; NoBuild = $true;
    Run = $true; AllowRunFailure = $true; RunArgs = @($aseRel, $pngRel, '9') }
Assert-True ($bad.runExitCode -ne 0 -and $bad.runOutput -match 'Unsupported aseprite frame') "Invalid frame accepted on Linux: $($bad | ConvertTo-Json -Compress)"
Assert-True ((Get-FileHash -LiteralPath $pngFull -Algorithm SHA256).Hash.ToLowerInvariant() -ceq $pngSha) 'Failed Linux import modified PNG'

$atlasRoot = Join-Path $root 'build/cross-linux/export-fixtures/atlas'
Reset-Dir $atlasRoot
[void][IO.Directory]::CreateDirectory((Join-Path $atlasRoot 'in'))
Copy-Item -LiteralPath (Join-Path $root 'assets/branding/default/icon-16.png') -Destination (Join-Path $atlasRoot 'in/a.png')
Copy-Item -LiteralPath (Join-Path $root 'assets/branding/default/icon-32.png') -Destination (Join-Path $atlasRoot 'in/b.png')
$atlas = Invoke-Cross @{ Entry = 'src/tools/AtlasBuild.wang'; OutDir = 'build/cross-linux/atlas-build'; Run = $true;
    RunArgs = @('--in', 'build/cross-linux/export-fixtures/atlas/in', '--out', 'build/cross-linux/export-fixtures/atlas/out',
        '--width', '64', '--height', '64', '--padding', '1', '--name', 'atlas') }
Assert-True ($atlas.ok -and $atlas.runExitCode -eq 0 -and $atlas.runOutput -match '"placed":2' -and $atlas.runOutput -match '"unplaced":0') "Linux AtlasBuild failed: $($atlas.runOutput)"
$atlasOut = Join-Path $root 'build/cross-linux/export-fixtures/atlas/out'
$atlasHashes = @{
    'atlas_0.png' = '0d7ff7382114fa9a5dcb98c69563adca9cde1d9e5ab19ef16718e3124b6e07e2'
    'atlas.atlas' = '9ef9d20396ce52dc4041e189ab0894d771ec8974bee81856e48a63ecfdb1581d'
    'atlas.json' = '46d5f52b71ff189dcda7ecd573002a085a40218d313b41f8f0a4c4ba3475ff75'
}
foreach ($name in $atlasHashes.Keys) {
    $file = Join-Path $atlasOut $name
    Assert-True (Test-Path -LiteralPath $file -PathType Leaf) "Linux atlas output missing: $name"
    $got = (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash.ToLowerInvariant()
    Assert-True ($got -ceq $atlasHashes[$name]) "Linux atlas $name digest mismatch: $got"
}

$texRoot = Join-Path $root 'build/cross-linux/export-fixtures/texture'
Reset-Dir $texRoot
$bgra = [byte[]]::new(64)
for ($i = 0; $i -lt 16; $i++) {
    $bgra[$i * 4] = 10
    $bgra[$i * 4 + 1] = 20
    $bgra[$i * 4 + 2] = 30
    $bgra[$i * 4 + 3] = 255
}
[IO.File]::WriteAllBytes((Join-Path $texRoot 'input.bgra'), $bgra)
$tex = Invoke-Cross @{ Entry = 'src/tools/TexturePack.wang'; OutDir = 'build/cross-linux/texture-pack';
    WorkingDir = 'build/cross-linux/export-fixtures/texture'; Run = $true; RunArgs = @('astc', '4', '4') }
Assert-True ($tex.ok -and $tex.runExitCode -eq 0 -and $tex.runOutput -match '"ok":true' -and $tex.runOutput -match '"bytes":152') "Linux TexturePack failed: $($tex.runOutput)"
$ktxFull = Join-Path $texRoot 'result.ktx'
$ktxBytes = [IO.File]::ReadAllBytes($ktxFull)
$ktxSha = (Get-FileHash -LiteralPath $ktxFull -Algorithm SHA256).Hash.ToLowerInvariant()
Assert-True ($ktxBytes.Length -eq 152 -and $ktxSha -ceq 'e2ba2882dada8e2d3ac2770935a7e3928f94d36c7ef1c8f9d0d60b949f872a6c') "Wrong Linux KTX: bytes=$($ktxBytes.Length) sha=$ktxSha"

. (Join-Path $PSScriptRoot 'gltf-fixtures.ps1')
$fx = New-GltfInspectFixtures $root
$gltfRun = Invoke-Cross @{ Entry = 'src/tools/GltfInspect.wang'; OutDir = 'build/cross-linux/gltf-inspect'; Run = $true; RunArgs = @($fx.Gltf) }
Assert-True ($gltfRun.ok -and $gltfRun.runExitCode -eq 0) "Linux glTF inspect failed: $($gltfRun | ConvertTo-Json -Compress)"
Assert-GltfInspectSummary $gltfRun.runOutput 'gltf' 'be-gltf-inspect-test'
$glbRun = Invoke-Cross @{ Entry = 'src/tools/GltfInspect.wang'; OutDir = 'build/cross-linux/gltf-inspect'; NoBuild = $true; Run = $true; RunArgs = @($fx.Glb) }
Assert-True ($glbRun.ok -and $glbRun.runExitCode -eq 0) "Linux GLB inspect failed: $($glbRun | ConvertTo-Json -Compress)"
Assert-GltfInspectSummary $glbRun.runOutput 'glb' 'be-gltf-inspect-glb'
$badRun = Invoke-Cross @{ Entry = 'src/tools/GltfInspect.wang'; OutDir = 'build/cross-linux/gltf-inspect'; NoBuild = $true; Run = $true; AllowRunFailure = $true; RunArgs = @($fx.Bad) }
Assert-True ($badRun.runExitCode -ne 0 -and $badRun.runOutput -match 'Invalid glTF') "Linux glTF invalid input accepted: $($badRun | ConvertTo-Json -Compress)"
$badUriRun = Invoke-Cross @{ Entry = 'src/tools/GltfInspect.wang'; OutDir = 'build/cross-linux/gltf-inspect'; NoBuild = $true; Run = $true; AllowRunFailure = $true; RunArgs = @($fx.BadUri) }
Assert-True ($badUriRun.runExitCode -ne 0 -and $badUriRun.runOutput -match 'Invalid glTF buffer uri') "Linux glTF traversal URI accepted: $($badUriRun | ConvertTo-Json -Compress)"

. (Join-Path $PSScriptRoot 'text-fixtures.ps1')
$txFx = New-TextInspectFixtures $root
$objRun = Invoke-Cross @{ Entry = 'src/tools/ObjInspect.wang'; OutDir = 'build/cross-linux/obj-inspect'; Run = $true; RunArgs = @($txFx.Obj) }
Assert-True ($objRun.ok -and $objRun.runExitCode -eq 0) "Linux OBJ inspect failed: $($objRun | ConvertTo-Json -Compress)"
Assert-ObjInspectSummary $objRun.runOutput
$badObj = Invoke-Cross @{ Entry = 'src/tools/ObjInspect.wang'; OutDir = 'build/cross-linux/obj-inspect'; NoBuild = $true; Run = $true; AllowRunFailure = $true; RunArgs = @($txFx.BadObj) }
Assert-True ($badObj.runExitCode -ne 0 -and $badObj.runOutput -match 'Invalid OBJ') "Linux bad OBJ accepted: $($badObj | ConvertTo-Json -Compress)"
$tiledRun = Invoke-Cross @{ Entry = 'src/tools/TiledInspect.wang'; OutDir = 'build/cross-linux/tiled-inspect'; Run = $true; RunArgs = @($txFx.Tiled) }
Assert-True ($tiledRun.ok -and $tiledRun.runExitCode -eq 0) "Linux Tiled inspect failed: $($tiledRun | ConvertTo-Json -Compress)"
Assert-TiledInspectSummary $tiledRun.runOutput
$badTiled = Invoke-Cross @{ Entry = 'src/tools/TiledInspect.wang'; OutDir = 'build/cross-linux/tiled-inspect'; NoBuild = $true; Run = $true; AllowRunFailure = $true; RunArgs = @($txFx.BadTiled) }
Assert-True ($badTiled.runExitCode -ne 0 -and $badTiled.runOutput -match 'Invalid Tiled map') "Linux bad Tiled map accepted: $($badTiled | ConvertTo-Json -Compress)"

. (Join-Path $PSScriptRoot 'save-fixtures.ps1')
$svFx = New-SaveCodecFixture $root
$svEnc = Invoke-Cross @{ Entry = 'src/tools/SaveCodec.wang'; OutDir = 'build/cross-linux/save-codec'; Run = $true; RunArgs = @('encrypt', $svFx.Key, $svFx.Input, $svFx.Sealed) }
Assert-True ($svEnc.ok -and $svEnc.runExitCode -eq 0) "Linux SaveCodec encrypt failed: $($svEnc | ConvertTo-Json -Compress)"
$svSealedBytes = (Get-Item -LiteralPath (Join-Path $root $svFx.Sealed)).Length
$svSealedSha = (Get-FileHash -LiteralPath (Join-Path $root $svFx.Sealed) -Algorithm SHA256).Hash.ToLowerInvariant()
Assert-SaveCodecSummary $svEnc.runOutput 'encrypt' $svSealedBytes $svSealedSha
$svDec = Invoke-Cross @{ Entry = 'src/tools/SaveCodec.wang'; OutDir = 'build/cross-linux/save-codec'; NoBuild = $true; Run = $true; RunArgs = @('decrypt', $svFx.Key, $svFx.Sealed, $svFx.Decoded) }
Assert-True ($svDec.ok -and $svDec.runExitCode -eq 0) "Linux SaveCodec decrypt failed: $($svDec | ConvertTo-Json -Compress)"
Assert-SaveCodecSummary $svDec.runOutput 'decrypt' $svFx.InputBytes $svFx.InputSha
if ((Get-FileHash -LiteralPath (Join-Path $root $svFx.Decoded) -Algorithm SHA256).Hash.ToLowerInvariant() -cne $svFx.InputSha) { throw 'Linux save roundtrip digest mismatch' }
$svBad = Invoke-Cross @{ Entry = 'src/tools/SaveCodec.wang'; OutDir = 'build/cross-linux/save-codec'; NoBuild = $true; Run = $true; AllowRunFailure = $true; RunArgs = @('decrypt', $svFx.WrongKey, $svFx.Sealed, $svFx.BadOut) }
Assert-True ($svBad.runExitCode -ne 0 -and $svBad.runOutput -match 'authentication failed') "Linux wrong save key accepted: $($svBad | ConvertTo-Json -Compress)"
if (Test-Path -LiteralPath (Join-Path $root $svFx.BadOut)) { throw 'Linux wrong save key wrote output' }

. (Join-Path $PSScriptRoot 'checkconfig-fixtures.ps1')
$ccFx = New-CheckConfigFixture $root
$ccRun = Invoke-Cross @{ Entry = 'src/tools/CheckConfig.wang'; OutDir = 'build/cross-linux/check-config'; WorkingDir = $ccFx.Dir; Run = $true }
Assert-True ($ccRun.ok -and $ccRun.runExitCode -eq 0) "Linux CheckConfig failed: $($ccRun | ConvertTo-Json -Compress)"
Assert-CheckConfigSummary $ccRun.runOutput $ccFx.Sha256

. (Join-Path $PSScriptRoot 'lz4-fixtures.ps1')
$lzFx = New-Lz4Fixture $root
$lzPack = Invoke-Cross @{ Entry = 'src/tools/Lz4Codec.wang'; OutDir = 'build/cross-linux/lz4-codec'; Run = $true;
    RunArgs = @('compress', $lzFx.InputRel, $lzFx.PackedRel) }
Assert-True ($lzPack.ok -and $lzPack.runExitCode -eq 0) "Linux LZ4 compress failed: $($lzPack | ConvertTo-Json -Compress)"
Assert-Lz4PackedSummary $lzPack.runOutput $lzFx
$lzPackedSha = (Get-FileHash -LiteralPath (Join-Path $root $lzFx.PackedRel) -Algorithm SHA256).Hash.ToLowerInvariant()
Assert-True ($lzPackedSha -ceq $lzFx.PackedSha256) "Linux LZ4 packed digest mismatch: $lzPackedSha"
$lzDecode = Invoke-Cross @{ Entry = 'src/tools/Lz4Codec.wang'; OutDir = 'build/cross-linux/lz4-codec'; NoBuild = $true; Run = $true;
    RunArgs = @('decompress', $lzFx.PackedRel, $lzFx.DecodedRel, '1048576') }
Assert-True ($lzDecode.ok -and $lzDecode.runExitCode -eq 0) "Linux LZ4 decompress failed: $($lzDecode | ConvertTo-Json -Compress)"
Assert-Lz4DecodedSummary $lzDecode.runOutput $lzFx
$lzDecodedSha = (Get-FileHash -LiteralPath (Join-Path $root $lzFx.DecodedRel) -Algorithm SHA256).Hash.ToLowerInvariant()
Assert-True ($lzDecodedSha -ceq $lzFx.InputSha256) "Linux LZ4 roundtrip digest mismatch: $lzDecodedSha"
$lzBad = Invoke-Cross @{ Entry = 'src/tools/Lz4Codec.wang'; OutDir = 'build/cross-linux/lz4-codec'; NoBuild = $true; Run = $true;
    AllowRunFailure = $true; RunArgs = @('decompress', $lzFx.InputRel, $lzFx.BadOutRel, '1048576') }
Assert-True ($lzBad.runExitCode -ne 0 -and $lzBad.runOutput -match 'Invalid LZ4 block') "Linux invalid LZ4 block accepted: $($lzBad | ConvertTo-Json -Compress)"
Assert-True (!(Test-Path -LiteralPath (Join-Path $root $lzFx.BadOutRel))) 'Linux invalid LZ4 decode wrote output'

[ordered]@{
    format = 'blackengine.cross-linux-suite/1'
    ok = $true
    target = 'x86_64-unknown-linux-gnu'
    smokeExeBytes = $smoke.exeBytes
    mainExeBytes = $main.exeBytes
    mainVersion = $version
    asepriteExeBytes = $ase.exeBytes
    asepritePngBytes = $pngBytes.Length
    asepriteSha256 = $pngSha
    asepriteRejections = 1
    atlasExeBytes = $atlas.exeBytes
    textureExeBytes = $tex.exeBytes
    textureKtxBytes = $ktxBytes.Length
    textureSha256 = $ktxSha
    gltfExeBytes = $gltfRun.exeBytes
    gltfTriangles = 1
    gltfRejections = 1
    checkConfigExeBytes = $ccRun.exeBytes
    checkConfigSha256 = $ccFx.Sha256
    lz4ExeBytes = $lzPack.exeBytes
    lz4PackedBytes = $lzFx.PackedBytes
    lz4PackedSha256 = $lzFx.PackedSha256
    lz4InputSha256 = $lzFx.InputSha256
    objExeBytes = $objRun.exeBytes
    tiledExeBytes = $tiledRun.exeBytes
    saveCodecExeBytes = $svEnc.exeBytes
    saveSealedBytes = $svSealedBytes
} | ConvertTo-Json -Compress