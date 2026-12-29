#requires -Version 7.5
# One-command Windows x86_64 cross-compilation regression suite (Kiri + MinGW + Wine).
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
$aseTest = Join-Path $PSScriptRoot 'test-aseprite-windows.ps1'
$exportTest = Join-Path $PSScriptRoot 'test-export-tools-windows.ps1'

function Assert-True([bool]$Condition, [string]$Message) { if (!$Condition) { throw $Message } }
function Invoke-JsonScript([string]$Script, [hashtable]$Params) {
    try { $raw = @(& $Script @Params) }
    catch {
        $entry = if ($Params['Entry']) { $Params['Entry'] } else { [IO.Path]::GetFileName($Script) }
        throw "Windows cross step failed ($entry): $_"
    }
    if ($raw.Count -ne 1) { throw "Expected one JSON line from $([IO.Path]::GetFileName($Script)), got $($raw.Count): $($raw -join ' | ')" }
    return ($raw[0] | ConvertFrom-Json -DateKind String)
}
function Add-Common([hashtable]$Params) {
    if ($Kiri) { $Params['Kiri'] = $Kiri }
    if ($WangLinux) { $Params['WangLinux'] = $WangLinux }
    if ($Image) { $Params['Image'] = $Image }
    if ($UseHostWang) { $Params['UseHostWang'] = $true }
    return $Params
}

$versionLine = Get-Content -LiteralPath (Join-Path $root 'src/main.wang') -Raw | Select-String -Pattern 'const VERSION: string = "([^"]+)"'
Assert-True ($null -ne $versionLine -and $versionLine.Matches.Count -eq 1) 'Could not read VERSION from src/main.wang'
$version = $versionLine.Matches[0].Groups[1].Value

$smoke = Invoke-JsonScript $cross (Add-Common @{
    Entry = 'scripts/kiri/windows-smoke.wang'
    OutDir = 'build/cross-windows/windows-smoke'
    Run = $true
})
Assert-True ($smoke.ok -and $smoke.runExitCode -eq 0 -and $smoke.runOutput -match 'kiri-wine-ok total = 45') "Windows smoke failed: $($smoke | ConvertTo-Json -Compress)"

$main = Invoke-JsonScript $cross (Add-Common @{
    Entry = 'src/main.wang'
    OutDir = 'build/cross-windows/blackengine'
    Run = $true
    RunArgs = @('version')
})
Assert-True ($main.ok -and $main.runExitCode -eq 0 -and $main.runOutput -match [regex]::Escape("blackengine $version")) "Windows engine main failed: $($main | ConvertTo-Json -Compress)"

$ase = Invoke-JsonScript $aseTest (Add-Common @{})
Assert-True ($ase.ok -and $ase.target -ceq 'x86_64-pc-windows-msvc' -and $ase.pngBytes -eq 86 -and
    $ase.sha256 -ceq '4ff93496d8ef27655f236281bf9c254b707f054505a6a477feb9650c79ecb723' -and $ase.rejections -eq 1) "Windows Aseprite test failed: $($ase | ConvertTo-Json -Compress)"

$export = Invoke-JsonScript $exportTest (Add-Common @{})
Assert-True ($export.ok -and $export.atlasPngBytes -gt 8 -and $export.textureKtxBytes -eq 152 -and
    $export.textureSha256 -ceq 'e2ba2882dada8e2d3ac2770935a7e3928f94d36c7ef1c8f9d0d60b949f872a6c') "Windows export tools failed: $($export | ConvertTo-Json -Compress)"

. (Join-Path $PSScriptRoot 'gltf-fixtures.ps1')
$fx = New-GltfInspectFixtures $root
$gltfRun = Invoke-JsonScript $cross (Add-Common @{
    Entry = 'src/tools/GltfInspect.wang'; OutDir = 'build/cross-windows/gltf-inspect'; Run = $true; RunArgs = @($fx.Gltf)
})
Assert-True ($gltfRun.ok -and $gltfRun.runExitCode -eq 0) "Windows glTF inspect failed: $($gltfRun | ConvertTo-Json -Compress)"
Assert-GltfInspectSummary $gltfRun.runOutput 'gltf' 'be-gltf-inspect-test'
$glbRun = Invoke-JsonScript $cross (Add-Common @{
    Entry = 'src/tools/GltfInspect.wang'; OutDir = 'build/cross-windows/gltf-inspect'; NoBuild = $true; Run = $true; RunArgs = @($fx.Glb)
})
Assert-True ($glbRun.ok -and $glbRun.runExitCode -eq 0) "Windows GLB inspect failed: $($glbRun | ConvertTo-Json -Compress)"
Assert-GltfInspectSummary $glbRun.runOutput 'glb' 'be-gltf-inspect-glb'
$badRun = Invoke-JsonScript $cross (Add-Common @{
    Entry = 'src/tools/GltfInspect.wang'; OutDir = 'build/cross-windows/gltf-inspect'; NoBuild = $true; Run = $true; AllowRunFailure = $true; RunArgs = @($fx.Bad)
})
Assert-True ($badRun.runExitCode -ne 0 -and $badRun.runOutput -match 'Invalid glTF') "Windows glTF invalid input accepted: $($badRun | ConvertTo-Json -Compress)"
$badUriRun = Invoke-JsonScript $cross (Add-Common @{
    Entry = 'src/tools/GltfInspect.wang'; OutDir = 'build/cross-windows/gltf-inspect'; NoBuild = $true; Run = $true; AllowRunFailure = $true; RunArgs = @($fx.BadUri)
})
Assert-True ($badUriRun.runExitCode -ne 0 -and $badUriRun.runOutput -match 'Invalid glTF buffer uri') "Windows glTF traversal URI accepted: $($badUriRun | ConvertTo-Json -Compress)"

. (Join-Path $PSScriptRoot 'text-fixtures.ps1')
$txFx = New-TextInspectFixtures $root
$objRun = Invoke-JsonScript $cross (Add-Common @{ Entry = 'src/tools/ObjInspect.wang'; OutDir = 'build/cross-windows/obj-inspect'; Run = $true; RunArgs = @($txFx.Obj) })
Assert-True ($objRun.ok -and $objRun.runExitCode -eq 0) "Windows OBJ inspect failed: $($objRun | ConvertTo-Json -Compress)"
Assert-ObjInspectSummary $objRun.runOutput
$badObj = Invoke-JsonScript $cross (Add-Common @{ Entry = 'src/tools/ObjInspect.wang'; OutDir = 'build/cross-windows/obj-inspect'; NoBuild = $true; Run = $true; AllowRunFailure = $true; RunArgs = @($txFx.BadObj) })
Assert-True ($badObj.runExitCode -ne 0 -and $badObj.runOutput -match 'Invalid OBJ') "Windows bad OBJ accepted: $($badObj | ConvertTo-Json -Compress)"
$tiledRun = Invoke-JsonScript $cross (Add-Common @{ Entry = 'src/tools/TiledInspect.wang'; OutDir = 'build/cross-windows/tiled-inspect'; Run = $true; RunArgs = @($txFx.Tiled) })
Assert-True ($tiledRun.ok -and $tiledRun.runExitCode -eq 0) "Windows Tiled inspect failed: $($tiledRun | ConvertTo-Json -Compress)"
Assert-TiledInspectSummary $tiledRun.runOutput
$badTiled = Invoke-JsonScript $cross (Add-Common @{ Entry = 'src/tools/TiledInspect.wang'; OutDir = 'build/cross-windows/tiled-inspect'; NoBuild = $true; Run = $true; AllowRunFailure = $true; RunArgs = @($txFx.BadTiled) })
Assert-True ($badTiled.runExitCode -ne 0 -and $badTiled.runOutput -match 'Invalid Tiled map') "Windows bad Tiled map accepted: $($badTiled | ConvertTo-Json -Compress)"

. (Join-Path $PSScriptRoot 'save-fixtures.ps1')
$svFx = New-SaveCodecFixture $root
$svEnc = Invoke-JsonScript $cross (Add-Common @{ Entry = 'src/tools/SaveCodec.wang'; OutDir = 'build/cross-windows/save-codec'; Run = $true; RunArgs = @('encrypt', $svFx.Key, $svFx.Input, $svFx.Sealed) })
Assert-True ($svEnc.ok -and $svEnc.runExitCode -eq 0) "Windows SaveCodec encrypt failed: $($svEnc | ConvertTo-Json -Compress)"
$svSealedBytes = (Get-Item -LiteralPath (Join-Path $root $svFx.Sealed)).Length
$svSealedSha = (Get-FileHash -LiteralPath (Join-Path $root $svFx.Sealed) -Algorithm SHA256).Hash.ToLowerInvariant()
Assert-SaveCodecSummary $svEnc.runOutput 'encrypt' $svSealedBytes $svSealedSha
$svDec = Invoke-JsonScript $cross (Add-Common @{ Entry = 'src/tools/SaveCodec.wang'; OutDir = 'build/cross-windows/save-codec'; NoBuild = $true; Run = $true; RunArgs = @('decrypt', $svFx.Key, $svFx.Sealed, $svFx.Decoded) })
Assert-True ($svDec.ok -and $svDec.runExitCode -eq 0) "Windows SaveCodec decrypt failed: $($svDec | ConvertTo-Json -Compress)"
Assert-SaveCodecSummary $svDec.runOutput 'decrypt' $svFx.InputBytes $svFx.InputSha
if ((Get-FileHash -LiteralPath (Join-Path $root $svFx.Decoded) -Algorithm SHA256).Hash.ToLowerInvariant() -cne $svFx.InputSha) { throw 'Windows save roundtrip digest mismatch' }
$svBad = Invoke-JsonScript $cross (Add-Common @{ Entry = 'src/tools/SaveCodec.wang'; OutDir = 'build/cross-windows/save-codec'; NoBuild = $true; Run = $true; AllowRunFailure = $true; RunArgs = @('decrypt', $svFx.WrongKey, $svFx.Sealed, $svFx.BadOut) })
Assert-True ($svBad.runExitCode -ne 0 -and $svBad.runOutput -match 'authentication failed') "Windows wrong save key accepted: $($svBad | ConvertTo-Json -Compress)"
if (Test-Path -LiteralPath (Join-Path $root $svFx.BadOut)) { throw 'Windows wrong save key wrote output' }

. (Join-Path $PSScriptRoot 'checkconfig-fixtures.ps1')
$ccFx = New-CheckConfigFixture $root
$ccRun = Invoke-JsonScript $cross (Add-Common @{
    Entry = 'src/tools/CheckConfig.wang'; OutDir = 'build/cross-windows/check-config';
    WorkingDir = $ccFx.Dir; Run = $true
})
Assert-True ($ccRun.ok -and $ccRun.runExitCode -eq 0) "Windows CheckConfig failed: $($ccRun | ConvertTo-Json -Compress)"
Assert-CheckConfigSummary $ccRun.runOutput $ccFx.Sha256

. (Join-Path $PSScriptRoot 'lz4-fixtures.ps1')
$lzFx = New-Lz4Fixture $root
$lzBuild = Add-Common @{ Entry = 'src/tools/Lz4Codec.wang'; OutDir = 'build/cross-windows/lz4-codec' }
$lzPack = Invoke-JsonScript $cross ($lzBuild + @{
    Run = $true; RunArgs = @('compress', $lzFx.InputRel, $lzFx.PackedRel)
})
Assert-True ($lzPack.ok -and $lzPack.runExitCode -eq 0) "Windows LZ4 compress failed: $($lzPack | ConvertTo-Json -Compress)"
Assert-Lz4PackedSummary $lzPack.runOutput $lzFx
$lzPackedSha = (Get-FileHash -LiteralPath (Join-Path $root $lzFx.PackedRel) -Algorithm SHA256).Hash.ToLowerInvariant()
Assert-True ($lzPackedSha -ceq $lzFx.PackedSha256) "Windows LZ4 packed digest mismatch: $lzPackedSha"
$lzDecode = Invoke-JsonScript $cross ($lzBuild + @{
    NoBuild = $true; Run = $true; RunArgs = @('decompress', $lzFx.PackedRel, $lzFx.DecodedRel, '1048576')
})
Assert-True ($lzDecode.ok -and $lzDecode.runExitCode -eq 0) "Windows LZ4 decompress failed: $($lzDecode | ConvertTo-Json -Compress)"
Assert-Lz4DecodedSummary $lzDecode.runOutput $lzFx
$lzDecodedSha = (Get-FileHash -LiteralPath (Join-Path $root $lzFx.DecodedRel) -Algorithm SHA256).Hash.ToLowerInvariant()
Assert-True ($lzDecodedSha -ceq $lzFx.InputSha256) "Windows LZ4 roundtrip digest mismatch: $lzDecodedSha"
$lzBad = Invoke-JsonScript $cross ($lzBuild + @{
    NoBuild = $true; Run = $true; AllowRunFailure = $true; RunArgs = @('decompress', $lzFx.InputRel, $lzFx.BadOutRel, '1048576')
})
Assert-True ($lzBad.runExitCode -ne 0 -and $lzBad.runOutput -match 'Invalid LZ4 block') "Windows invalid LZ4 block accepted: $($lzBad | ConvertTo-Json -Compress)"
Assert-True (!(Test-Path -LiteralPath (Join-Path $root $lzFx.BadOutRel))) 'Windows invalid LZ4 decode wrote output'

[ordered]@{
    format = 'blackengine.cross-windows-suite/1'
    ok = $true
    target = 'x86_64-pc-windows-msvc'
    smokeExeBytes = $smoke.exeBytes
    mainExeBytes = $main.exeBytes
    mainVersion = $version
    asepriteExeBytes = $ase.exeBytes
    asepritePngBytes = $ase.pngBytes
    asepriteSha256 = $ase.sha256
    asepriteRejections = $ase.rejections
    atlasExeBytes = $export.atlasExeBytes
    atlasPngBytes = $export.atlasPngBytes
    textureExeBytes = $export.textureExeBytes
    textureKtxBytes = $export.textureKtxBytes
    textureSha256 = $export.textureSha256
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