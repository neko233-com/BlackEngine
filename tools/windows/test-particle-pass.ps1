# Exercise the actual player GPU emitters, independent of game/particle simulation.
param([ValidateSet('all','wgl','d3d12')][string]$GraphicsBackend='all')
$ErrorActionPreference='Stop'
. "$PSScriptRoot/msvc.ps1"
$base=(New-Item -ItemType Directory -Path "$PSScriptRoot/../../build/particle-pass-$([guid]::NewGuid().ToString('N'))").FullName
Write-Host "Particle GPU probe: $base"
$header=@'
#define NOMINMAX
#define BE_PROJECT_GAME 1
#define BE_PARTICLES 1
#include <iostream>
#include <vector>
#include <stdexcept>
#include <cstring>
#include <cstdint>
#include <array>
struct BeParticleBatch { unsigned count=0; bool canvas=false; float data[4096*8]; };
struct ProbeLog { void record(const char*,int,const unsigned char* = nullptr) {} } playerJournal;
'@
$probe=@'
constexpr int sizePx=127, mid=sizePx/2;
using Frame=std::vector<unsigned char>;
void checkPixel(const Frame& frame,int x,int y,int r,int g,int b,const char* test) {
    const auto p=frame.data()+((mid+y)*sizePx+mid+x)*4;
    if (abs(p[2]-r)>2 || abs(p[1]-g)>2 || abs(p[0]-b)>2 || p[3]!=255) {
        std::cerr << test << " at " << x << "," << y << ": got RGBA "
                  << int(p[2]) << "," << int(p[1]) << "," << int(p[0]) << "," << int(p[3])
                  << " expected " << r << "," << g << "," << b << ",255\n";
        throw std::runtime_error("Unexpected particle readback");
    }
}
#ifndef BE_D3D12
auto glState() {
    // Also catch state changes that happen not to affect this test pattern.
    const GLenum keys[]={0x8B8D /* program */,0x85B5 /* VAO */,0x8894 /* ARRAY_BUFFER */,
        GL_CULL_FACE,GL_BLEND,GL_DEPTH_TEST,GL_DEPTH_WRITEMASK,GL_DEPTH_FUNC,
        0x80C8,0x80C9,0x80CA,0x80CB /* blend RGB / alpha factors */};
    std::array<GLint,_countof(keys)> result{};
    for (unsigned i=0;i<result.size();++i) glGetIntegerv(keys[i],&result[i]);
    if (glGetError()!=GL_NO_ERROR) throw std::runtime_error("State query failed");
    return result;
}
#endif
void run(HWND hwnd) {
#ifdef BE_D3D12
    BeD3D12 gpu(hwnd,true);
#else
    BeWGL gpu(hwnd,true);
#endif
    std::vector<BYTE> pixels(512*512*4,255);
    auto texture=gpu.texture(512,512,1,pixels.data());
    float c[96]{};
    c[0]=c[5]=c[10]=c[15]=c[20]=c[21]=c[93]=1;
    c[23]=-1;
    c[94]=c[95]=sizePx;
#ifdef BE_PROJECT_SPRITES
    float instances[]={.5f,.5f,1,1,0,255,1,0};
    unsigned mesh=0;
    int count=1;
#else
    // Solid blue, z=0, ending at clip x=0.25. The particle's right edge
    // remains visible even while the center is behind this surface.
    const float vertices[]={
        -1,-1,0,0,0,1,255,0,0,0,0, .25f,-1,0,0,0,1,255,0,0,0,0, .25f,1,0,0,0,1,255,0,0,0,0,
        -1,-1,0,0,0,1,255,0,0,0,0, .25f,1,0,0,0,1,255,0,0,0,0, -1,1,0,0,0,1,255,0,0,0,0};
    auto mesh=gpu.mesh(vertices,sizeof(vertices));
    const float* instances=nullptr;
    int count=6;
#endif
    BeParticleBatch fx{};
    Frame image(sizePx*sizePx*4);
    auto render=[&](){gpu.draw(sizePx,sizePx,texture,mesh,count,c,instances,image.data(),fx);};
    render();
    auto baseline=image;
    checkPixel(baseline,0,0,0,0,255,"baseline");
#ifndef BE_D3D12
    auto initial=glState();
#endif
    auto verify=[&](){
        render();
#ifndef BE_D3D12
        if (initial!=glState()) throw std::runtime_error("WGL state leaked");
#endif
    };
    // Pixel center exactly at clip origin; clipW=2, radius=32 pixels.
    auto set=[&](unsigned index,float z,float color,float alpha) {
        const float data[]={0,0,z,2,128.f/sizePx,128.f/sizePx,color,alpha};
        std::memcpy(fx.data+index*8,data,sizeof(data));
    };
    set(0,1,0xff0000,1);
    fx.count=1;
#ifndef BE_PROJECT_SPRITES
    verify();
    checkPixel(image,0,0,0,0,255,"occluded world");
    checkPixel(image,24,0,123,19,32,"unoccluded world edge");
#endif
    fx.canvas=true;
    verify();
    checkPixel(image,0,0,255,0,0,"overlay");
    checkPixel(image,-16,0,191,0,64,"falloff");
    checkPixel(image,-24,24,0,0,255,"outside circle");
#ifndef BE_PROJECT_SPRITES
    fx.canvas=false;
#endif
    set(0,0,0xff0000,.5f);
    verify();
    checkPixel(image,0,0,128,0,128,"coplanar alpha");
    // Deliberately submit the nearer particle first: a depth write here
    // would incorrectly hide the later, farther, translucent green one.
    set(0,-1,0xff0000,.5f);
    set(1,-.5f,0x00ff00,.5f);
    fx.count=2;
    verify();
    checkPixel(image,0,0,64,128,64,"instance order and no depth writes");
    fx.count=4096;
    for (unsigned i=2;i+1<fx.count;++i) set(i,-.5f,0,0);
    set(fx.count-1,0,0xffff00,1);
    verify();
    checkPixel(image,0,0,255,255,0,"full capacity");
    fx.count=0;
    verify();
    if (image!=baseline) throw std::runtime_error("Main pass did not recover");
    fx.count=4097;
    try { render(); } catch (const std::runtime_error&) {
        fx.count=0;
        verify();
        if (image!=baseline) throw std::runtime_error("Invalid batch changed subsequent frame");
        return;
    }
    throw std::runtime_error("Oversized batch not rejected");
}
int main() try {
    WNDCLASSW wc{};
    wc.hInstance=GetModuleHandleW(nullptr);
    wc.lpfnWndProc=DefWindowProcW;
    wc.lpszClassName=L"BeParticleProbe";
    wc.style=CS_OWNDC;
    if (!RegisterClassW(&wc)) throw std::runtime_error("Window registration failed");
    auto hwnd=CreateWindowW(wc.lpszClassName,L"",WS_POPUP,0,0,sizePx,sizePx,nullptr,nullptr,wc.hInstance,nullptr);
    if (!hwnd) throw std::runtime_error("Probe HWND creation failed");
    run(hwnd);
    DestroyWindow(hwnd);
    std::cout << "Particle pass verified\n";
    return 0;
} catch (const std::exception& e) { std::cerr<<e.what()<<"\n"; return 1; }
'@
$results=@()
foreach ($api in 'wgl','d3d12') {
    if ($GraphicsBackend -ne 'all' -and $api -ne $GraphicsBackend) { continue }
    foreach ($pipeline in 'mesh','sprite') {
        $sprites=$pipeline -eq 'sprite'
        $dir=(New-Item -ItemType Directory -Path "$base/$api-$pipeline").FullName
        $unit="$dir/probe.cpp"
        $header | Set-Content -LiteralPath $unit -Encoding ascii
        if ($sprites) { Add-Content -LiteralPath $unit -Value '#define BE_PROJECT_SPRITES 1' }
        $res=@()
        if ($api -eq 'd3d12') {
            Add-Content -LiteralPath $unit -Value '#define BE_D3D12 1'
            & "$PSScriptRoot/emit-d3d12.ps1" -Unit $unit
            & "$PSScriptRoot/emit-hlsl.ps1" -Directory $dir -Fxc (Join-Path (Split-Path $rc) 'fxc.exe') -Sprites:$sprites -Particles
            Push-Location -LiteralPath $dir
            try {
                '305 RCDATA "vertex.cso"','306 RCDATA "pixel.cso"','307 RCDATA "particle-vs.cso"','308 RCDATA "particle-ps.cso"' |
                    Set-Content -LiteralPath probe.rc -Encoding ascii
                & $rc /nologo /fo probe.res probe.rc
                if ($LASTEXITCODE) { throw 'Failed to embed probe shaders' }
            } finally { Pop-Location }
            $res=@("$dir/probe.res")
        } else {
            & "$PSScriptRoot/emit-wgl.ps1" -Unit $unit -Sprites:$sprites
        }
        Add-Content -LiteralPath $unit -Value $probe -Encoding ascii
        $flags=@(
            '/nologo','/std:c++17','/O2','/EHsc','/utf-8','/MT'
            "/I$vc/include","/I$include/ucrt","/I$include/shared","/I$include/um","/I$include/winrt"
            "/Fo$dir/probe.obj","/Fe$dir/probe.exe",$unit
            '/link','/MACHINE:X64',"/LIBPATH:$vc/lib/x64","/LIBPATH:$lib/ucrt/x64","/LIBPATH:$lib/um/x64",'user32.lib','gdi32.lib'
        )
        & "$vc/bin/Hostx64/x64/cl.exe" @res @flags
        if ($LASTEXITCODE) { throw "$api-$pipeline compilation failed" }
        $p=Start-Process -FilePath "$dir/probe.exe" -PassThru -WindowStyle Hidden -WorkingDirectory $dir -RedirectStandardOutput "$dir/result.txt" -RedirectStandardError "$dir/renderer.txt"
        if (!$p.WaitForExit(30000)) { $p.Kill(); throw "$api-$pipeline timed out" }
        $p.WaitForExit()
        $renderer=[IO.File]::ReadAllText("$dir/renderer.txt").Trim()
        if ($p.ExitCode -ne 0 -or [IO.File]::ReadAllText("$dir/result.txt").Trim() -cne 'Particle pass verified' -or !$renderer.StartsWith("$($api.ToUpperInvariant()) renderer:")) {
            throw "$api-$pipeline failed ($($p.ExitCode)): $renderer"
        }
        Write-Host "PASS $api-$pipeline : $renderer"
        $results += [ordered]@{ backend=$api; pipeline=$pipeline; renderer=$renderer; canvas=$true; depthTested=!$sprites; baselineRestored=$true; capacity=4096 }
    }
}
ConvertTo-Json -InputObject $results | Set-Content -LiteralPath "$base/summary.json" -Encoding utf8NoBOM
