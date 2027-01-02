# Builds an isolated 960x540 readback experiment, not an official Player.
#requires -Version 7.5
param(
    [Parameter(Mandatory)][string]$WorkspaceRoot,
    [Parameter(Mandatory)][string]$WideLab,
    [Parameter(Mandatory)][string]$TemplateRun,
    [string]$Texture0,[string]$Texture1,[string]$Texture0Sha256,[string]$Texture1Sha256
)
$ErrorActionPreference='Stop'; $PSNativeCommandUseErrorActionPreference=$false
. "$PSScriptRoot/paths.ps1"
$engine=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$project=(Resolve-Path -LiteralPath $WorkspaceRoot).Path
$wide=(Resolve-Path -LiteralPath $WideLab).Path
$template=(Resolve-Path -LiteralPath $TemplateRun).Path
function Assert-Workspace([string]$Path) {
    $path=[IO.Path]::GetFullPath($Path)
    $relative=[IO.Path]::GetRelativePath($project,$path).Replace('\','/')
    if ([IO.Path]::IsPathRooted($relative) -or $relative -ceq '..' -or $relative.StartsWith('../')) { throw "Path outside workspace: $path" }
    $item=Get-BeStaticPlainPath $path
    return $item
}
function Assert-Pinned([string]$Path,[string]$Hash) {
    $item=Assert-Workspace $Path
    if($item.PSIsContainer -or (Get-FileHash -LiteralPath $item.FullName).Hash -cne $Hash){throw "Unexpected pinned experiment input: $Path"}
}
$null=Assert-Workspace $engine; $null=Assert-Workspace $wide; $null=Assert-Workspace $template
foreach($row in @(
    @('player.cpp','6F10CD6BC318BCBDFBF671943DAE51A8F03EAC82210D1B15621B8F71AD456279'),
    @('control/BlackEngine.manifest','AD2716DCCCBC7C3F34C9726D942705120999A4B79CD5CAB12758791CB0F7ACAE'),
    @('control/app.ico','61CC3A183F20FA04D3ADDD0E7C2F1471232C2C77B4DCFB7858D1B5BCCDB73D26'),
    @('control/base.beaudio','09FFF018088CD378964256358AB79319C3956A8C799E0533788C6B3D14B48D9A'),
    @('control/base.bemesh','A3B0F0CDB9AF4F2093E52E8242DFECF7E006CF0167E6143FD4A79470AB40A345'),
    @('control/base.betex','A0FF44A0FC2278393DFD62BB9DE78202F3352BCBD565E1708705D048D62FAC91'),
    @('control/pixel.cso','3B0F7CF408A9645CA85F4B6EEB193ADE02A3FB36FF207EB7715BFC861AEE0271'),
    @('control/vertex.cso','E0DCDF843F497DC56A66444FCF56CFF4AA4EE750399A96C257AD53E51D96B1EC'),
    @('control/gameplay.wanglib','4CFCD65B8E27A69CAB4FB9F6489CC1B23C6B8680CCCE208D89B52A44EBEC6D3C'),
    @('control/windows-player.wanglib','3215AE585FDCB17EB9A6EC33DBBD78402541B884B8976E78ED7E9A38A130202E'),
    @('control/wang_embed.dll','A2C5E72E73FC6E70BAB8B730C0A81244AA8E62AD3F65D6416482F7E02639059E')
)) { Assert-Pinned (Join-Path $wide $row[0]) $row[1] }
Assert-Pinned "$template/sdk/wang_embed.dll.lib" '25067B457C3A449CFB186D2D9262D9383C70B5798A0EE56FB3E7D3FBAE798F68'
Assert-Pinned "$template/engine/tools/ios/WangEmbed.h" 'CE1B54769201B4B2951E7BB287C717580CDD2F24E49252A1A76C8BD0B4F2C8AC'
Assert-Pinned "$template/native/base.bemesh" '2EA3E72F5D521B9121F5BEADA9CF46C05FECBE515C7DB5738E56F0BEF6723A08'
Assert-Pinned "$template/native/gameplay.wanglib" '6DBC26A4DC4DC8B21F649CD566C7591DFC867387361CDDB2AD6CA4EC017D59D6'
$parent=Join-Path $engine 'build/static-two-gpu'
$build=Join-Path $engine 'build'
if ([IO.Path]::Exists($build)) { $null=Assert-Workspace $build }
else { [IO.Directory]::CreateDirectory($build) | Out-Null; $null=Assert-Workspace $build }
if ([IO.Path]::Exists($parent)) { $null=Assert-Workspace $parent }
else { [IO.Directory]::CreateDirectory($parent) | Out-Null }
$null=Assert-Workspace $parent
$run=Join-Path $parent ('run-'+[guid]::NewGuid().ToString('N'))
if([IO.Path]::Exists($run)){throw 'Run path exists'}
[IO.Directory]::CreateDirectory($run) | Out-Null
[IO.File]::WriteAllText("$run/.owned",'static-two-layer-gpu/1')
. "$engine/tools/windows/msvc.ps1"
# Preserve the already generated platform/window prefix and regenerate the
# D3D12 host from this clone's actual guarded emitters.
$origin=[IO.File]::ReadAllText("$wide/player.cpp").Replace("`r`n","`n")
$marker="`n#ifdef BE_PROFILE_IDS`n#include <psapi.h>"
$at=$origin.IndexOf($marker,[StringComparison]::Ordinal)
if($at -lt 0 -or $origin.IndexOf($marker,$at+$marker.Length,[StringComparison]::Ordinal) -ge 0){throw 'Host emitter boundary was not unique'}
$candidate=Join-Path $run 'emitted-player.cpp'
[IO.File]::WriteAllText($candidate,$origin.Substring(0,$at)+"`n",[Text.UTF8Encoding]::new($false))
& "$engine/tools/windows/emit-host.ps1" -Unit $candidate -GraphicsBackend d3d12

# Default inputs are synthetic. Optional real BTX1 snapshots remain
# caller-supplied, inside WorkspaceRoot, and pinned by explicit digests.
function Write-Synthetic([string]$path,[int]$width,[int]$height,[int]$seed) {
    $bytes=[byte[]]::new(12+4*$width*$height)
    [Array]::Copy([Text.Encoding]::ASCII.GetBytes('BTX1'),$bytes,4)
    [Array]::Copy([BitConverter]::GetBytes([uint32]$width),0,$bytes,4,4)
    [Array]::Copy([BitConverter]::GetBytes([uint32]$height),0,$bytes,8,4)
    for($y=0;$y -lt $height;$y++){for($x=0;$x -lt $width;$x++){
        $at=12+4*($y*$width+$x)
        $bytes[$at]=[byte](($x*17+$y*3+$seed)%256); $bytes[$at+1]=[byte](($x*5+$y*19+2*$seed)%256)
        $bytes[$at+2]=[byte](($x*11+$y*7+3*$seed)%256); $bytes[$at+3]=255
    }}
    $stream=[IO.File]::Open($path,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
    try{$stream.Write($bytes,0,$bytes.Length)}finally{$stream.Dispose()}
}
if (($Texture0 -or $Texture1 -or $Texture0Sha256 -or $Texture1Sha256) -and
    (!$Texture0 -or !$Texture1 -or $Texture0Sha256 -cnotmatch '^[A-Fa-f0-9]{64}$' -or $Texture1Sha256 -cnotmatch '^[A-Fa-f0-9]{64}$')) {
    throw 'Provide both textures and both SHA-256 digests, or no textures for synthetic tests'
}
if ($Texture0) {
    $earth=(Resolve-Path -LiteralPath $Texture0).Path; $loading=(Resolve-Path -LiteralPath $Texture1).Path
    Assert-Pinned $earth $Texture0Sha256.ToUpperInvariant(); Assert-Pinned $loading $Texture1Sha256.ToUpperInvariant()
} else {
    $earth=Join-Path $run 'synthetic-0.btx'; $loading=Join-Path $run 'synthetic-1.btx'
    Write-Synthetic $earth 17 13 31; Write-Synthetic $loading 31 7 149
}
$negative=Join-Path $run 'axis-negative.btx'; Write-Synthetic $negative 2049 1 3
$hash0=(Get-FileHash -LiteralPath $earth).Hash; $hash1=(Get-FileHash -LiteralPath $loading).Hash
# The run is a newly owned private directory; this writer is not a general
# concurrent exclusive-output API and is not shipped as a Player/cooker.
$env:CWANG='0'
Push-Location $project
try {
    & wang build-bin "$PSScriptRoot/ProbePack.wang" --target windows --no-plugins -o "$run/packer"
    if($LASTEXITCODE -ne 0){throw 'Wang packer compile failed'}
    $exe=@(Get-ChildItem "$run/packer" -Filter '*.exe' -File)
    if($exe.Count -ne 1){throw 'Expected one packer'}
    & $exe[0].FullName $earth $loading "$run/base.bts"
    if($LASTEXITCODE -ne 0){throw 'Wang two-layer packing failed'}
    & $exe[0].FullName $loading $earth "$run/swapped.bts"
    if($LASTEXITCODE -ne 0){throw 'Wang reversed-layer packing failed'}
} finally { Pop-Location }
if((Get-FileHash $earth).Hash -cne $hash0 -or (Get-FileHash $loading).Hash -cne $hash1){throw 'Decoded source changed'}

# Two original control triangles share geometry and flags. Retarget only the
# second triangle from layer 1 (code 1 -> flags 7) to layer 2 (code 267 ->
# flags 11), preserving spin/tint bits. The unmodified scene is the reference.
$scene=[IO.File]::ReadAllBytes("$wide/control/base.bemesh")
if($scene.Length -ne 348){throw 'Unexpected reference mesh'}
[IO.File]::WriteAllBytes("$run/reference.bemesh",$scene)
# Independent white, single-triangle renders identify the exact pixel
# coverage of triangle 0 and 1; their BE2 headers/camera stay unchanged.
for($tri=0;$tri -lt 2;$tri++) {
    $mask=[byte[]]::new(216)
    [Array]::Copy($scene,0,$mask,0,84)
    [Array]::Copy($scene,84+$tri*132,$mask,84,132)
    [IO.File]::WriteAllBytes("$run/mask$tri.bemesh",$mask)
}
for($v=0;$v -lt 3;$v++) {
    $offset=84+132+$v*44+40
    if([BitConverter]::ToSingle($scene,$offset) -ne 1){throw 'Unexpected control binding'}
    [Array]::Copy([BitConverter]::GetBytes([single]267),0,$scene,$offset,4)
}
# Emit the same two triangles as a one-page BEM3, to exercise the actual
# chunked-scene path while the unchanged BE2 references remain independent.
$bem3=[byte[]]::new(24+84+4+264)
[Array]::Copy([Text.Encoding]::ASCII.GetBytes('BEM3'),0,$bem3,0,4)
[Array]::Copy([BitConverter]::GetBytes([uint32]1),0,$bem3,4,4)
[Array]::Copy([BitConverter]::GetBytes([uint32]1),0,$bem3,12,4)
[Array]::Copy([BitConverter]::GetBytes([uint32]2),0,$bem3,16,4)
[Array]::Copy($scene,0,$bem3,24,84)
[Array]::Copy([BitConverter]::GetBytes([uint32]2),0,$bem3,108,4)
[Array]::Copy($scene,84,$bem3,112,264)
[IO.File]::WriteAllBytes("$run/dual.bemesh",$bem3)
$required=0
& "$engine/tools/update-player.ps1" -Scene -ValidatePayload $bem3 -LayerCount ([ref]$required)
if($required -ne 2){throw 'BEM3 validation did not identify both layers'}
$required=0
& "$engine/tools/update-player.ps1" -Scene -ValidatePayload ([IO.File]::ReadAllBytes("$run/reference.bemesh")) -LayerCount ([ref]$required)
if($required -ne 1){throw 'Reference scene should use one layer'}
$required=0
& "$engine/tools/update-player.ps1" -Scene -ValidatePayload ([IO.File]::ReadAllBytes("$template/native/base.bemesh")) -LayerCount ([ref]$required)
if($required -ne 2){throw 'Project template scene should require exactly two layers'}

# Compile stock HLSL as a single-layer reference and a two-Texture2D variant.
$shader=Join-Path $run 'shaders'; [IO.Directory]::CreateDirectory($shader) | Out-Null
$fxc=Join-Path (Split-Path $rc) 'fxc.exe'
& "$engine/tools/windows/emit-hlsl.ps1" -Directory $shader -Fxc $fxc
if((Get-FileHash "$shader/pixel.cso").Hash -cne (Get-FileHash "$wide/control/pixel.cso").Hash -or
   (Get-FileHash "$shader/vertex.cso").Hash -cne (Get-FileHash "$wide/control/vertex.cso").Hash){throw 'Stock shader differs from source Player'}
$dualShader=Join-Path $run 'dual-shaders'; [IO.Directory]::CreateDirectory($dualShader) | Out-Null
& "$engine/tools/windows/emit-hlsl.ps1" -Directory $dualShader -Fxc $fxc -StaticTwoTextures

function RcPath([string]$p){return [IO.Path]::GetFullPath($p).Replace('\','/')}
function Build-Player([string]$kind,[string]$mesh,[string]$texture,[string]$unit,[string]$pixel,[string]$gameplay="$wide/control/gameplay.wanglib") {
    $dir=Join-Path $run $kind; [IO.Directory]::CreateDirectory($dir) | Out-Null
    [IO.File]::Copy("$wide/control/wang_embed.dll","$dir/wang_embed.dll",$false)
    $digest=(Get-FileHash -LiteralPath $mesh).Hash
    $source=[IO.File]::ReadAllText($unit)
    $pattern='(?m)^#define BE_BASE_SCENE_SHA256 "[A-F0-9]{64}"\r?$'
    if([regex]::Matches($source,$pattern).Count -ne 1){throw 'Unexpected scene digest definition'}
    $source=[regex]::Replace($source,$pattern,('#define BE_BASE_SCENE_SHA256 "'+$digest+'"'))
    [IO.File]::WriteAllText("$dir/player.cpp",$source,[Text.UTF8Encoding]::new($false))
    $assets=@(
        '1 24 "'+(RcPath "$wide/control/BlackEngine.manifest")+'"'
        '101 ICON "'+(RcPath "$wide/control/app.ico")+'"'
        '301 RCDATA "'+(RcPath $texture)+'"'
        '302 RCDATA "'+(RcPath "$wide/control/base.beaudio")+'"'
        '303 RCDATA "'+(RcPath $mesh)+'"'
        '305 RCDATA "'+(RcPath "$shader/vertex.cso")+'"'
        '306 RCDATA "'+(RcPath $pixel)+'"'
        '313 RCDATA "'+(RcPath $gameplay)+'"'
        '314 RCDATA "'+(RcPath "$wide/control/windows-player.wanglib")+'"'
    )
    [IO.File]::WriteAllLines("$dir/player.rc",$assets,[Text.Encoding]::ASCII)
    & $rc /nologo /fo "$dir/player.res" "$dir/player.rc"
    if($LASTEXITCODE -ne 0){throw "resource compile failed: $kind"}
    $flags=@('/nologo','/std:c++17','/O2','/DNDEBUG','/MT','/utf-8','/EHsc','/guard:cf',
        '/DBE_WIDTH=3840','/DBE_HEIGHT=2160','/DBE_HAS_BASE_TEXTURE','/DBE_HAS_BASE_AUDIO','/DBE_RECOVERY_PROBE=1',
        "/I$vc/include", "/I$include/ucrt", "/I$include/shared", "/I$include/um", "/I$include/winrt", "/I$template/engine/tools/ios",
        "/Fo$dir/player.obj", "/Fe$dir/player.exe", "$dir/player.cpp", "$template/sdk/wang_embed.dll.lib", "$dir/player.res",
        '/link','/MANIFEST:NO','/SUBSYSTEM:WINDOWS','/MACHINE:X64','/OPT:REF','/OPT:ICF','/DYNAMICBASE','/NXCOMPAT','/HIGHENTROPYVA','/GUARD:CF',
        "/LIBPATH:$vc/lib/x64", "/LIBPATH:$lib/ucrt/x64", "/LIBPATH:$lib/um/x64", 'user32.lib','gdi32.lib')
    if($kind -in 'dual','swapped','dual4','swapped4','project4','project4_swapped') { $flags=@('/DBE_STATIC_TWO_TEXTURES=1')+$flags }
    if($kind -in 'dual4','swapped4','project4','project4_swapped') { $flags=@('/DBE_MSAA4=1','/DBE_TEST_MSAA_TELEMETRY=1')+$flags }
    elseif($kind -in 'ref0','ref1') { $flags=@('/DBE_WIDE_EMBEDDED_PNG=1')+$flags }
    & "$vc/bin/Hostx64/x64/cl.exe" @flags
    if($LASTEXITCODE -ne 0){throw "compile failed: $kind"}
}
Build-Player 'dual' "$run/dual.bemesh" "$run/base.bts" $candidate "$dualShader/pixel.cso"
Build-Player 'swapped' "$run/dual.bemesh" "$run/swapped.bts" $candidate "$dualShader/pixel.cso"
Build-Player 'dual4' "$run/dual.bemesh" "$run/base.bts" $candidate "$dualShader/pixel.cso"
Build-Player 'swapped4' "$run/dual.bemesh" "$run/swapped.bts" $candidate "$dualShader/pixel.cso"
Build-Player 'project4' "$template/native/base.bemesh" "$run/base.bts" $candidate "$dualShader/pixel.cso" "$template/native/gameplay.wanglib"
Build-Player 'project4_swapped' "$template/native/base.bemesh" "$run/swapped.bts" $candidate "$dualShader/pixel.cso" "$template/native/gameplay.wanglib"
Build-Player 'ref0' "$run/reference.bemesh" $earth "$wide/player.cpp" "$shader/pixel.cso"
Build-Player 'ref1' "$run/reference.bemesh" $loading "$wide/player.cpp" "$shader/pixel.cso"
Build-Player 'stock' "$run/reference.bemesh" "$wide/control/base.betex" $candidate "$shader/pixel.cso"
Build-Player 'stock_ref' "$run/reference.bemesh" "$wide/control/base.betex" "$wide/player.cpp" "$shader/pixel.cso"
Build-Player 'stock_reject' "$run/reference.bemesh" $negative $candidate "$shader/pixel.cso"
Build-Player 'mask0' "$run/mask0.bemesh" "$wide/control/base.betex" "$wide/player.cpp" "$shader/pixel.cso"
Build-Player 'mask1' "$run/mask1.bemesh" "$wide/control/base.betex" "$wide/player.cpp" "$shader/pixel.cso"
$programs=@{}; $programResources=@{}
foreach($name in 'dual','swapped','dual4','swapped4','project4','project4_swapped','ref0','ref1','stock','stock_ref','stock_reject','mask0','mask1') {
    $programs[$name]=(Get-FileHash -LiteralPath "$run/$name/player.exe").Hash
    $programResources[$name]=(Get-FileHash -LiteralPath "$run/$name/player.res").Hash
}
[IO.File]::WriteAllText("$run/evidence.json",(@{schema='static-two-layer-gpu/1';source0=$hash0;source1=$hash1;
    emitted_source=(Get-FileHash -LiteralPath $candidate).Hash;programs=$programs;program_resources=$programResources;
    project_scene='2EA3E72F5D521B9121F5BEADA9CF46C05FECBE515C7DB5738E56F0BEF6723A08'; project_gameplay='6DBC26A4DC4DC8B21F649CD566C7591DFC867387361CDDB2AD6CA4EC017D59D6';
    stock_texture=(Get-FileHash "$wide/control/base.betex").Hash;
    texture=(Get-FileHash "$run/base.bts").Hash;swapped_texture=(Get-FileHash "$run/swapped.bts").Hash;dual_scene=(Get-FileHash "$run/dual.bemesh").Hash;
    mask0_scene=(Get-FileHash "$run/mask0.bemesh").Hash;mask1_scene=(Get-FileHash "$run/mask1.bemesh").Hash;
    reference_scene=(Get-FileHash "$run/reference.bemesh").Hash} | ConvertTo-Json))
"RUN_DIRECTORY=$run"
