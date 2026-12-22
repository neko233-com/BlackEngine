#requires -Version 7.5
# Execute the exported portable Wang translation unit. This is NOT a Swift or Metal test.
param([switch]$Models,[switch]$Game,[switch]$Sprites,[switch]$InvalidSprites,[switch]$Framework)
$ErrorActionPreference = 'Stop'
if (!$IsWindows) { throw 'This ABI probe requires x64 MSVC' }
. "$PSScriptRoot/windows/msvc.ps1"
$root = Split-Path $PSScriptRoot
$out = [IO.Directory]::CreateDirectory("$root/build/apple-bridge/$([guid]::NewGuid().ToString('N'))").FullName
$work = [IO.Directory]::CreateTempSubdirectory('be-bridge-')
try {
    $tmp = $work.FullName
    $sample = if ($Models) { 'models' } else { 'behavior' }
    if ($Framework) { $Game = $true }
    if ($InvalidSprites) { $Sprites = $true }
    if ($Sprites) {
        $Game = $true
        $project="$out/夜园 2D"
        if ($Framework) { & "$PSScriptRoot/new-framework-game.ps1" -Template demo2d -Project $project }
        else { & "$PSScriptRoot/templates.ps1" -Action Create -Id demo2d -ScenePreset gameplay -Project $project }
        if ($InvalidSprites) {
            # Corrupt only the newly extracted test project. Exercise the actual exported ABI,
            # including failures at the very last float and writes past the instance budget.
            $file = "$project/src/gameplay.wang"
            $source = [IO.File]::ReadAllText($file)
            $writer = '    p.Sprites(width, height);'
            if ($source.Split($writer,[StringSplitOptions]::None).Length -ne 2) {throw 'Expected one sprite writer'}
            $cases = @'
    p.Sprites(width, height);
    if (width == 1) { p.batch.Clear(); }
    if (width == 2) { p.batch.Push(0.0); }
    if (width == 3) { while (p.batch.Len() < 8200) { p.batch.Push(0.0); } }
    if (width == 4) { p.batch.Set(4, 256.0); }
    if (width == 5) { p.batch.Set(5, 42.5); }
    if (width == 6) { p.batch.Set(6, 1.01); }
    if (width == 7) { p.batch.Set(2, 0.0); }
    if (width == 8) { p.batch.Set(3, -1.0); }
    if (width == 9) { p.batch.Set(p.batch.Len() - 1, 70000.0); }
'@
            [IO.File]::WriteAllText($file,$source.Replace($writer,$cases))
        }
        & "$PSScriptRoot/player.ps1" ios -Project $project -OutDir $out
        $sample='player'
    } elseif ($Game) {
        $project="$out/星岛 3D"
        if ($Framework) { & "$PSScriptRoot/new-framework-game.ps1" -Template demo3d -Project $project }
        else { & "$PSScriptRoot/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $project }
        & "$PSScriptRoot/player.ps1" ios -Project $project -OutDir $out
        $sample='gameplay'
    } else {
        & "$PSScriptRoot/player.ps1" ios -Graph "$root/assets/$sample.graph.json" -OutDir $out
    }
    [IO.Compression.ZipFile]::ExtractToDirectory("$out/BlackEngine-iOS.zip",$tmp)
    $player = "$tmp/Player"
    $source = @(Get-ChildItem $player -Filter '*.cpp' -File)
    if ($source.Count -ne 1) { throw 'Expected exactly one AOT unit' }
    $scope = if ($Game) { (& "$PSScriptRoot/player-identity.ps1" -Project $project).applicationId } else { '' }
    if (![IO.File]::ReadAllText("$player/SceneBuild.swift").Contains('static let applicationID = "' + $scope + '"')) { throw 'Incorrect update domain' }
    foreach ($file in 'Behavior.swift','Player.swift','Feed.swift','BundleFeed.swift','Player.metal','UpdateSignature.swift','../SignatureProbe.swift','../archive.ps1') {
        $original = Join-Path "$PSScriptRoot/ios" (Split-Path $file -Leaf)
        if ((Get-FileHash "$player/$file").Hash -ne (Get-FileHash $original).Hash) {
            throw "Stale or missing exported source: $file"
        }
    }
    # Compile the exact exported unit and call its public C functions from a separate TU.
    @'
#include "Bridge.h"
#include <chrono>
#include <cmath>
#include <cstdio>
#include <fstream>
static int64_t cursor(int64_t id, int64_t age, int64_t phase) {
    return (id*65536+age)*360+phase;
}
int main() {
#ifdef MODEL_PACKAGE
    if (BEPrepare()!=1) return 7;
#else
    int32_t count=0;
    float *data=BEGeometry(&count);
    if (!data || count!=1176 || data[21]!=-16777216 || data[22]!=27 || data[23]!=10) return 1;
    std::ofstream file("embedded.bemesh",std::ios::binary);
    file.write(reinterpret_cast<const char*>(data),count*sizeof(float));
    file.close();
    BEFree(data);
    if (!file) return 2;
#endif
#ifdef MIRRORED_PACKAGE
    constexpr int positiveX=1, negativeX=2;
    float initial[68]{};
    auto probe=BEGameCreate();
    if (!probe || !BEGameFrame(probe,0,0,initial)) return 41;
    float origin=initial[4];
    if (!BEGameFrame(probe,1,2,initial) || initial[4]>=origin ||
        !BEGameFrame(probe,1,128,initial) || initial[4]!=origin ||
        !BEGameFrame(probe,1,1,initial) || initial[4]<=origin) return 42;
    BEGameDestroy(probe);
    std::puts("Framework: right moves -X and left moves +X");
#else
    constexpr int positiveX=2, negativeX=1;
#endif
#ifdef SPRITE_PACKAGE
    if (!BEGameEnabled() || !BESpritesEnabled()) return 18;
    void *g=BEGameCreate();
    float p[68], batch[8193]={};
    batch[8192]=99;
    if (!g || !BEGameFrame(g,0,0,p) || p[4]!=64 || p[6]!=64 || p[0]!=0) return 19;
    if (BEGameSpeed(nullptr,1) || BEGameSpeed(g,-1) || BEGameSpeed(g,5) ||
        !BEGameSpeed(g,4) || !BEGameFrame(g,2,positiveX,p) || p[0]!=8 || p[4]<=64) return 28;
    float savedX=p[4];
    if (!BEGameSpeed(g,3) || BEGameSpeed(g,99) || !BEGameFrame(g,0,0,p) || p[4]!=savedX ||
        !BEGameFrame(g,1,0,p) || p[0]!=11 || !BEGameSpeed(g,0) ||
        !BEGameFrame(g,1,0,p) || p[0]!=12 || !BEGameFrame(g,1,128,p) || p[0]!=0) return 29;
    std::puts("Sprites: 4x -> 3x -> compiled speed, position retained, 8/11/12 ticks");
    if (BEGameSprites(g,0,1080,batch)!=-1 || BEGameSprites(nullptr,1920,1080,batch)!=-1 ||
        BEGameSprites(g,65537,1080,batch)!=-1 || BEGameSprites(g,1920,1080,nullptr)!=-1) return 20;
    int peak=0;
#ifdef INVALID_SPRITES
    for(int i=1;i<=9;++i) {
        for(float& x : batch) x=99;
        if (BEGameSprites(g,i,90,batch)!=-1) return 26;
        for(float x : batch) if(x!=99) return 27;
    }
    std::puts("Invalid project: 9 malformed batches rejected, output untouched");
#endif
    auto clock=std::chrono::steady_clock::now();
    for (int i=1;i<=2057;i++) {
        if (!BEGameFrame(g,1,0,p) || p[0]!=i) return 21;
        int n=BEGameSprites(g,i%2?1920:1080,i%2?1080:1920,batch);
        if (n<50 || n>1024 || batch[2]!=1 || batch[3]!=1 || batch[8192]!=99) return 22;
        if (n>peak) peak=n;
    }
    if (p[2]!=1 || p[1]!=288 || p[8]!=23 || p[15]!=3) return 23;
    if (!BEGameFrame(g,8,positiveX,p) || p[0]!=2057 || !BEGameFrame(g,1,32,p) || p[2]!=0 || p[15]!=0) return 24;
    if (!BEGameFrame(g,1,positiveX,p) || p[4]<=64 || !BEGameFrame(g,1,128,p) || p[4]!=64 || p[0]!=0) return 25;
    auto us=std::chrono::duration_cast<std::chrono::microseconds>(std::chrono::steady_clock::now()-clock).count();
    std::printf("Sprites: 2057 frames, 23 kills, score 288, choose + restart, peak %d instances, %.2f us/frame\n",peak,double(us)/2057);
    BEGameDestroy(g);
#elif defined(GAME_PACKAGE)
    if (BEGameEnabled()!=1) return 8;
    void* g=BEGameCreate();
    void* other=BEGameCreate();
    float p[68] = {};
    if (!g || !other || g==other || !BEGameFrame(g,0,255,p) || p[1]!=0 || p[4]!=0 || p[3]!=3) return 9;
    if (BEGameFrame(nullptr,1,0,p) || BEGameFrame(g,1,0,nullptr) || BEGameFrame(g,-1,0,p) ||
        BEGameFrame(g,9,2,p) || BEGameFrame(g,1,256,p) || BEGameFrame(g,1,-1,p)) return 10;
    auto startGame=std::chrono::steady_clock::now();
    for(int i=0;i<1000;++i) {
        for(int tick=0;tick<24;++tick) if(!BEGameFrame(g,1,positiveX,p)) return 11;
        if (std::abs(p[4]-1.92f)>.00001f || p[11]==100 || p[1]!=0) return 12;
        if (!BEGameFrame(g,1,64,p) || p[11]!=100 || p[1]!=1 || p[2]!=1) return 13;
        if (!BEGameFrame(g,8,32,p) || p[0]<=0 || p[11]!=100 || p[1]!=1) return 14;
        if (!BEGameFrame(other,0,0,p) || p[1]!=0 || p[4]!=0 || p[11]==100) return 15;
        if (!BEGameFrame(g,1,128,p) || p[0]!=0 || p[1]!=0 || p[4]!=0 || p[11]==100) return 16;
    }
    if (!BEGameSpeed(g,4) || !BEGameFrame(g,6,positiveX,p) || std::abs(p[4]-1.92f)>.00001f ||
        !BEGameSpeed(g,0) || !BEGameFrame(g,1,64,p) || p[1]!=1) return 30;
    if (!BEGameSpeed(g,2) || BEGameSpeed(g,5) || !BEGameFrame(g,1,negativeX,p) ||
        std::abs(p[4]-1.76f)>.00001f || p[1]!=1 || p[11]!=100 ||
        !BEGameFrame(other,1,positiveX,p) || std::abs(p[4]-.08f)>.00001f || p[1]!=0) return 31;
    std::puts("Game: speed 4x -> compiled -> 2x, pickup retained, other session stayed at 1x");
    BEGameDestroy(g);
    BEGameDestroy(other);
    auto us=std::chrono::duration_cast<std::chrono::microseconds>(std::chrono::steady_clock::now()-startGame).count();
    std::printf("Game: 1000 replays, 34000 ticks, two isolated instances, %.3f ms\n",double(us)/1000);
#else
    if (BEGameEnabled()!=0 || BEGameCreate() || BEGameSpeed(nullptr,1)) return 17;
#endif
    if (BEStep(cursor(10,5,14),0,1,0,0,20,30,1)!=cursor(20,0,14)*256) return 3;
    if (BEStep(cursor(30,0,37),137,0,120,10,10,20,-3)!=cursor(10,0,37)*256+17) return 4;
    if (BEStep(cursor(65535,65535,359),240,0,0,0,0,0,30)!=cursor(65535,65535,359)*256) return 5;
    int64_t state=cursor(10,0,0);
    const int countTicks=100000;
    auto start=std::chrono::steady_clock::now();
    for (int i=0;i<countTicks;++i) state=BEStep(state,1,0,0,0,20,30,1)/256;
    auto ns=std::chrono::duration_cast<std::chrono::nanoseconds>(std::chrono::steady_clock::now()-start).count();
    if (state!=cursor(10,65535,countTicks%360)) return 6;
    std::printf("MSVC C ABI: %d ticks, %.1f ns/call, cursor=%lld\n",countTicks,double(ns)/countTicks,(long long)state);
}
'@ | Set-Content -LiteralPath "$tmp/abi.cpp" -Encoding utf8NoBOM
    Push-Location $tmp
    try {
        $flags = @('/nologo','/std:c++17','/O2','/DNDEBUG','/DWANG_MODE_APP','/MT','/utf-8','/EHsc',
            "/I$vc/include","/I$include/ucrt","/I$include/shared","/I$include/um","/I$player")
        if ($Sprites) { $flags += '/DSPRITE_PACKAGE' }
        elseif ($Game) { $flags += '/DGAME_PACKAGE' }
        if ($InvalidSprites) { $flags += '/DINVALID_SPRITES' }
        if ($Framework) { $flags += '/DMIRRORED_PACKAGE' }
        if ($Models -or $Game) {
            $flags += '/DMODEL_PACKAGE'
            $hash = (Get-FileHash "$player/default.bemesh").Hash.ToLowerInvariant()
            if (![IO.File]::ReadAllText("$player/SceneBuild.swift").Contains($hash)) { throw 'Model digest mismatch' }
            Copy-Item -LiteralPath "$player/default.bemesh" -Destination "$tmp/embedded.bemesh"
        } elseif (Test-Path -LiteralPath "$player/default.bemesh") { throw 'Stale model in primitive build' }
        $compiler = "$vc/bin/Hostx64/x64/cl.exe"
        & $compiler @flags /c "/Fo$tmp/player.obj" $source[0].FullName
        if ($LASTEXITCODE) { throw 'Exported Wang AOT compilation failed' }
        & $compiler @flags "/Fo$tmp/abi.obj" "/Fe$tmp/abi.exe" "$tmp/abi.cpp" "$tmp/player.obj" /link /MACHINE:X64 "/LIBPATH:$vc/lib/x64" "/LIBPATH:$lib/ucrt/x64" "/LIBPATH:$lib/um/x64"
        if ($LASTEXITCODE) { throw 'AOT test driver link failed' }
        & "$tmp/abi.exe"
        if ($LASTEXITCODE) { throw "AOT bridge mismatch $LASTEXITCODE" }
        Copy-Item "$tmp/embedded.bemesh" -Destination $out
    } finally { Pop-Location }
    $color = @{}
    if ($Sprites) { $color.Tint = '42DEAD' }
    & "$PSScriptRoot/cook-scene.ps1" -Scene "$root/assets/$sample.scene.json" -OutFile "$out/cooked.bemesh" @color
    $hash = (Get-FileHash "$out/embedded.bemesh").Hash
    if ($hash -ne (Get-FileHash "$out/cooked.bemesh").Hash) { throw "AOT geometry differs from BE2: $hash; $out" }
    "PASS Windows execution of exported C ABI (not an Apple build): $hash; $out"
} finally {
    $item = Get-Item -LiteralPath $work.FullName
    if ($item.Parent.FullName -eq [IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetTempPath()) -and
        $item.Name.StartsWith('be-bridge-') -and !$item.LinkType) {
        Remove-Item -LiteralPath $item.FullName -Recurse -Force
    }
}
