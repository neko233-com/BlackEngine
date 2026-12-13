#requires -Version 7.5
# Verify newly exported ZIPs. Running the portable Wang bridge is NOT an
# Apple build. On macOS also type-check the Swift target and compile MSL.
param([switch]$RequireXcode)
$ErrorActionPreference='Stop'
if ($RequireXcode -and !$IsMacOS) { throw 'Requires macOS + iPhoneOS SDK + Metal toolchain' }
if (!$IsMacOS -and !$IsWindows) { throw 'Run on Windows x64 or macOS' }
if ($IsWindows) { . "$PSScriptRoot/../windows/msvc.ps1" }
$root=(Get-Item "$PSScriptRoot/../..").FullName
$run=[IO.Directory]::CreateDirectory("$root/build/ios-particles/$([guid]::NewGuid().ToString('N'))").FullName
Write-Host "Evidence: $run"
$probe=@'
#include "Bridge.h"
#include <cmath>
#include <cstdio>
#include <cstring>
#include <fstream>
#define CHECK(test) do { if (!(test)) { std::fprintf(stderr,"check failed at %d: %s\n",__LINE__,#test); return 1; } } while(0)
int main() {
    float vp[16], pose[68]{};
    std::ifstream mesh("Player/default.bemesh",std::ios::binary);
    CHECK(mesh.read(reinterpret_cast<char*>(vp),sizeof vp));
    CHECK(BEPrepare()==1 && BEGameEnabled()==1 && BEParticlesMode()==MODE && BESpritesEnabled()==SPRITES);
    void* game=BEGameCreate();
    void* fx=BEParticlesCreate();
    CHECK(game && fx);
    float out[32769]{}, saved[32768]{};
    out[32768]=12345;
    auto draw=[&](){ return BEParticlesDraw(fx,vp,960,540,pose[0],out); };
    auto step=[&](int n,int mask,int speed) {
        return BEGameFrame(game,n,mask,pose)==1 && BEParticlesAdvance(fx,n,mask,speed,pose[0])==1;
    };
    CHECK(step(0,0,0) && BEParticlesTick(fx)==0 && BEParticlesHash(fx)==614020720 && draw()==0);
    CHECK(step(8,0,0) && BEParticlesTick(fx)==8 && BEParticlesHash(fx)==2065112692);
    int count=draw();
    CHECK(count==48 && out[32768]==12345);
    for (int i=0;i<count;i++) {
        auto p=out+8*i;
        for(int j=0;j<8;j++) CHECK(std::isfinite(p[j]));
        CHECK(p[3]>0 && std::abs(p[2])<=p[3] && p[4]>0 && p[5]>0 && p[6]==0xffb84d);
        CHECK(std::abs(p[7]-41.f/48)<1e-5f && std::abs(p[4]*960-p[5]*540)<1e-4f);
        if(MODE==1 && i) { auto prev=p-8; CHECK(p[2]/p[3]<=prev[2]/prev[3]); }
        if(MODE==2) CHECK(p[3]==1 && p[2]==0 && std::abs(p[0])*480<=57 && p[1]*270>=123 && p[1]*270<=208);
    }
    const auto bytes=count*8*sizeof(float);
    std::memcpy(saved,out,bytes);
    CHECK(step(0,0,0) && draw()==count && !std::memcmp(out,saved,bytes));
    CHECK(BEGameSpeed(game,4)==1 && step(2,0,4) && BEParticlesTick(fx)==16 && BEParticlesHash(fx)==434063869);
    CHECK(BEGameSpeed(game,0)==1 && step(1,128,0) && BEParticlesTick(fx)==0 && draw()==0);
    CHECK(step(8,0,0) && draw()==count && !std::memcmp(out,saved,bytes));
    if (SPRITES) {
        // An eight-step batch crosses the upgrade boundary. A later
        // redraw, paused batch and the upgrade choice all consume zero.
        for (int i=8;i<2064;i+=8) CHECK(step(8,0,0));
        CHECK(pose[0]==2057 && pose[2]==1 && BEParticlesTick(fx)==2057);
        CHECK(step(0,0,0) && step(8,0,0) && step(1,16,0) && pose[2]==0);
        CHECK(BEParticlesTick(fx)==2057 && BEParticlesHash(fx)==1454079053 && out[32768]==12345);
        CHECK(step(1,0,0) && BEParticlesTick(fx)==2058);
    }
    std::printf("mode=%d sprites=%d instances=%d tick=%lld hash=%lld\n",MODE,SPRITES,count,
                (long long)BEParticlesTick(fx),(long long)BEParticlesHash(fx));
    CHECK(BEParticlesSpace(fx)==MODE && BEParticlesCandidate(fx,nullptr)==fx);
    int32_t v[10]={1,MODE-1,233,48,48,24,0,1000,0,0xffb84d};
    CHECK(BEParticlesCandidate(fx,v)==fx);
    auto held=BEParticlesHash(fx);
    v[3]=4097;
    CHECK(!BEParticlesCandidate(fx,v) && BEParticlesHash(fx)==held);
    v[3]=7;
    v[1]=0;
    if (SPRITES) CHECK(!BEParticlesCandidate(fx,v));
    v[1]=1;
    v[9]=0x11abef;
    auto replace=[&](const int32_t* config) {
        auto* candidate=BEParticlesCandidate(fx,config);
        if (!candidate || candidate==fx) return false;
        BEParticlesDestroy(fx);
        fx=candidate;
        return BEParticlesTick(fx)==0;
    };
    CHECK(replace(v) && BEParticlesSpace(fx)==2 && draw()==0);
    CHECK(step(1,0,0) && BEParticlesTick(fx)==1 && draw()==7 && out[6]==v[9]);
    CHECK(step(1,128,0) && step(1,0,0) && draw()==7 && out[6]==v[9]);
    v[0]=0;
    CHECK(replace(v) && BEParticlesSpace(fx)==0 && step(8,0,0) && draw()==0 && BEParticlesTick(fx)==0);
    CHECK(replace(nullptr) && BEParticlesSpace(fx)==MODE && step(8,0,0) && draw()==count);
    CHECK(BEParticlesHash(fx)==2065112692 && out[6]==0xffb84d && out[32768]==12345);
    BEParticlesDestroy(fx);
    BEGameDestroy(game);
}
'@

function Test-PortableBridge([string]$unit,[int]$mode,[int]$sprite) {
    Set-Content -LiteralPath probe.cpp -Encoding ascii -Value $probe
    if ($IsWindows) {
        $flags=@('/nologo','/std:c++17','/O2','/DNDEBUG','/DWANG_MODE_APP','/MT','/utf-8','/EHsc',
            "/I$vc/include","/I$include/ucrt","/I$include/shared","/I$include/um",'/IPlayer')
        $cc="$vc/bin/Hostx64/x64/cl.exe"
        & $cc @flags /c /Foplayer.obj $unit *> compile.log
        if ($LASTEXITCODE) { throw "Cannot compile exported C++: $pwd/compile.log" }
        & $cc @flags "/DMODE=$mode" "/DSPRITES=$sprite" /Foprobe.obj /Feprobe.exe probe.cpp player.obj /link /MACHINE:X64 "/LIBPATH:$vc/lib/x64" "/LIBPATH:$lib/ucrt/x64" "/LIBPATH:$lib/um/x64" *>> compile.log
        if ($LASTEXITCODE) { throw "Cannot link iOS bridge test: $pwd/compile.log" }
        $result=& ./probe.exe
    } else {
        & xcrun --sdk macosx clang++ -std=c++17 -O2 -DWANG_MODE_APP -IPlayer "-DMODE=$mode" "-DSPRITES=$sprite" $unit probe.cpp -o probe
        if ($LASTEXITCODE) { throw "Cannot compile portable bridge at $pwd" }
        $result=& ./probe
    }
    if ($LASTEXITCODE -or $result -cnotmatch "^mode=$mode sprites=$sprite instances=48 tick=\d+ hash=\d+$") {
        throw "Apple export bridge failed at $pwd"
    }
    $result
}

$reports=foreach ($template in 'demo3d','demo2d') {
    $project="$run/$template"
    $sprites=$template -eq 'demo2d'
    $null=& "$root/tools/templates.ps1" -Action Create -Id $template -ScenePreset gameplay -Project $project
    $file="$project/assets/particles.json"
    if (Test-Path -LiteralPath $file) { throw 'Expected unconfigured template' }
    $modes=$sprites ? @('disabled','canvas','invalid') : @('missing','world','canvas')
    foreach ($space in $modes) {
        $mode=switch ($space) { world {1} canvas {2} default {0} }
        $dir="$run/$template-$space"
        $zip="$dir/BlackEngine-iOS.zip"
        if ($space -ne 'missing') {
            [ordered]@{format='blackengine.particles/1';enabled=($space -ne 'disabled')
                canvas=($space -in 'canvas','disabled');seed=233;count=48;life=48;interval=24
                x=0;y=1000;z=0;rgb='FFB84D'} | ConvertTo-Json | Set-Content -LiteralPath $file -Encoding utf8NoBOM
            $assetHash=(Get-FileHash -LiteralPath $file).Hash
        }
        Write-Host "$template $space"
        try { $null=& "$root/tools/player.ps1" ios -Project $project -OutDir $dir }
        catch {
            if ($space -ne 'invalid' -or $_.Exception.Message -notlike '*2D particles must use Canvas*') { throw }
            if ((Test-Path -LiteralPath $zip) -or (Get-FileHash -LiteralPath $file).Hash -cne $assetHash) {
                throw 'Invalid 2D world request modified source or produced output'
            }
            continue
        }
        if ($space -eq 'invalid') { throw 'Invalid sprite world mode was accepted' }
        [IO.Compression.ZipFile]::ExtractToDirectory($zip,"$dir/export")
        Push-Location "$dir/export"
        try {
            $units=@(Get-ChildItem Player -File -Filter '*.cpp')
            if ($units.Count -ne 1) { throw 'Expected one generated AOT translation unit' }
            $source=Get-Content -LiteralPath $units[0].FullName -Raw
            $header=Get-Content -LiteralPath Player/Bridge.h -Raw
            $spec=Get-Content -LiteralPath project.yml -Raw
            $active=[bool]$mode
            if (($spec -cmatch '(?m)^\s*SWIFT_ACTIVE_COMPILATION_CONDITIONS:[^\r\n]*\bBE_PARTICLES\b') -ne $active -or
                (Test-Path -LiteralPath Player/Particle.metal -PathType Leaf) -ne $active -or
                $source.Contains('fn_m0__project_vfx_create(') -ne $active -or
                $source.Contains('#define BE_PROJECT_SPRITES 1') -ne $sprites) {
                throw "Mismatched shader, compiler condition or emitter in $zip"
            }
            foreach ($name in 'Mode','Create','Destroy','Advance','Draw','Tick','Hash','Candidate','Space') {
                if ($header.Contains("BEParticles$name(") -ne $active -or $source.Contains("BEParticles$name(") -ne $active) {
                    throw "Unexpected export for BEParticles$name in $zip"
                }
            }
            $sources='Player.swift','Player.metal','PadState.swift','BundleFeed.swift'
            if ($active) { $sources+='Particle.metal' }
            foreach ($fileName in $sources) {
                if ((Get-FileHash -LiteralPath "Player/$fileName").Hash -cne (Get-FileHash -LiteralPath "$PSScriptRoot/$fileName").Hash) {
                    throw "Stale iOS source: $fileName"
                }
            }
            if ($IsMacOS) { & "$PSScriptRoot/check-sources.ps1" -Particles:$active }
            $abi=if ($active) { Test-PortableBridge $units[0].FullName $mode ([int]$sprites) }
            [ordered]@{template=$template;space=$space;zip=$zip;sha256=(Get-FileHash -LiteralPath $zip).Hash;bridge=$abi}
        } finally { Pop-Location }
    }
}
if ($reports.Count -ne 5) { throw 'Incomplete export matrix' }
if (!$IsMacOS) { Write-Host 'SKIP Swift iPhoneOS type-check and Metal compile: macOS/Xcode unavailable' }
[ordered]@{exports=$reports;invalidSpriteRejected=$true;candidateLifecycle=$true;abiHost=($IsMacOS ? 'macOS' : 'Windows')
    appleTypecheckAndShaderCompile=$IsMacOS;signedBuild=$false;deviceVerified=$false} |
    ConvertTo-Json -Depth 4 | Tee-Object -FilePath "$run/report.json"
