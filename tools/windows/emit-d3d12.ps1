# Append only the D3D12 platform ABI to the temporary Wang native host.
# Embedded DXBC: main 305/306, optional particles 307/308 and post 309/310.
param([Parameter(Mandatory)][string]$Unit)
$ErrorActionPreference='Stop'
Add-Content -LiteralPath $Unit -Encoding utf8NoBOM -Value ([IO.File]::ReadAllText("$PSScriptRoot/../GeometryPages.h"))
Add-Content -LiteralPath $Unit -Encoding utf8NoBOM -Value @'

#include <windows.h>
#include <dxgi1_4.h>
#include <d3d12.h>
#include <wrl/client.h>
#include <algorithm>
#include <array>
#include <iterator>
#include <map>
#include <vector>
#include <stdexcept>
#include <iostream>
#include <cstring>
#include <cstdio>
#pragma comment(lib,"dxgi.lib")
#pragma comment(lib,"d3d12.lib")

#if defined(BE_MSAA4) && (!defined(BE_PROJECT_GAME) || defined(BE_PROJECT_SPRITES) || defined(BE_POST) || defined(BE_PARTICLES))
#error BE_MSAA4 is limited to the 3D Player without post or particles
#endif
#if defined(BE_STATIC_TWO_TEXTURES) && (!defined(BE_PROJECT_GAME) || defined(BE_PROJECT_SPRITES) || defined(BE_POST) || defined(BE_PARTICLES) || defined(BE_PRESENTATION))
#error BE_STATIC_TWO_TEXTURES requires a static 3D Player without post, particles or presentation
#endif

#ifdef BE_PLAYER_HUD
#include <sstream>
// The view owns no scene resources. Keep adjacent same-color spans together
// and replay them after post, before probe readback and presentation.
struct BeHud {
    struct Run { unsigned color; std::vector<D3D12_RECT> rects; };
    std::vector<Run> runs;
    std::string previous;
    int width=0,height=0,spans=0;
    void rect(int x,int y,int w,int h,unsigned color) {
        if (spans>=131072) return;
        int left=std::max(0,x),top=std::max(0,y);
        int right=std::min(width,x+w),bottom=std::min(height,y+h);
        if (left>=right || top>=bottom) return;
        if(runs.empty() || runs.back().color!=color) runs.push_back({color,{}});
        runs.back().rects.push_back({left,top,right,bottom}); ++spans;
    }
    void text(int x,int y,int w,unsigned color,const std::string& label) {
        if(w<1 || w>8192 || label.empty() || label.size()>512) return;
        wchar_t value[512]{};
        const int n=MultiByteToWideChar(CP_UTF8,MB_ERR_INVALID_CHARS,label.data(),int(label.size()),value,512);
        if(!n) return;
        HDC dc=CreateCompatibleDC(nullptr);
        if(!dc) return;
        BITMAPINFO info{};
        info.bmiHeader.biSize=sizeof(BITMAPINFOHEADER);
        info.bmiHeader.biWidth=w; info.bmiHeader.biHeight=-24;
        info.bmiHeader.biPlanes=1; info.bmiHeader.biBitCount=32;
        void* pixels=nullptr;
        HBITMAP bitmap=CreateDIBSection(dc,&info,DIB_RGB_COLORS,&pixels,nullptr,0);
        HFONT font=CreateFontW(-16,0,0,0,FW_NORMAL,FALSE,FALSE,FALSE,DEFAULT_CHARSET,
                              OUT_DEFAULT_PRECIS,CLIP_DEFAULT_PRECIS,ANTIALIASED_QUALITY,DEFAULT_PITCH,L"Segoe UI");
        if(bitmap && pixels && font){
            auto old=SelectObject(dc,bitmap);auto prior=SelectObject(dc,font);
            PatBlt(dc,0,0,w,24,BLACKNESS);
            SetBkMode(dc,TRANSPARENT);SetTextColor(dc,RGB(255,255,255));TextOutW(dc,0,2,value,n);GdiFlush();
            auto data=static_cast<const BYTE*>(pixels);
            for(int j=0;j<24;++j){
                int start=-1;
                for(int i=0;i<=w;++i){
                    if(i<w && data[(j*w+i)*4]>80){if(start<0) start=i;}
                    else if(start>=0){rect(x+start,y+j,i-start,1,color);start=-1;}
                }
            }
            SelectObject(dc,prior);SelectObject(dc,old);
        }
        if(font) DeleteObject(font);
        if(bitmap) DeleteObject(bitmap);
        DeleteDC(dc);
    }
    void update(const std::string& data,int w,int h,std::vector<RECT>& hits){
        if(data==previous && w==width && h==height) return;
        previous=data;width=w;height=h;spans=0;runs.clear();hits.clear();
        std::istringstream rows(data);std::string row;
        while(std::getline(rows,row) && spans<131072){
            std::istringstream cells(row);char kind;int x,y,a,b;unsigned color;
            if(!(cells>>kind>>x>>y>>a>>b>>color) || color>0xffffff ||
               x< -10000000 || x>10000000 || y< -10000000 || y>10000000 ||
               a< -10000000 || a>10000000 || b< -10000000 || b>16777215) continue;
            if(kind=='Q') rect(x,y,a,b,color);
            if(kind=='H') hits.push_back({x,y,x+a,y+b});
            if(kind=='T'){std::string label;cells.get();std::getline(cells,label);text(x,y,a,color,label);}
            if(kind=='L'){
                int steps=std::max(std::abs(x-a),std::abs(y-b));
                if(steps>65536) continue;
                for(int i=0;i<=steps && spans<131072;++i){
                    double t=steps?double(i)/steps:0;
                    rect(x+int(std::round(t*(a-x))),y+int(std::round(t*(b-y))),2,2,color);
                }
            }
        }
    }
    void record(ID3D12GraphicsCommandList* list,D3D12_CPU_DESCRIPTOR_HANDLE target) const {
        for(const auto& run:runs){
            const auto c=run.color;
            const float rgba[]={float(c>>16)/255.f,float((c>>8)&255)/255.f,float(c&255)/255.f,1.f};
            list->ClearRenderTargetView(target,rgba,UINT(run.rects.size()),run.rects.data());
        }
    }
};
#endif

struct BeD3D12 {
#ifdef BE_PLAYER_HUD
    const BeHud* hud=nullptr;
#endif
    BeOwner rhi{beFrameOwners()==3};
    struct DeviceLost : std::runtime_error { using std::runtime_error::runtime_error; };
private:
    template<class T> using Ref = Microsoft::WRL::ComPtr<T>;
    using Resource = Ref<ID3D12Resource>;
    static constexpr UINT frames=2, constantBytes=512, instanceBytes=1024*32;
#ifdef BE_PARTICLES
    // Append after sprites, never overwrite their upload before the slot fence.
    static constexpr UINT particleOffset=constantBytes+instanceBytes, particleStride=8*sizeof(float);
    static constexpr UINT contentBytes=particleOffset+sizeof(BeParticleBatch::data);
    Ref<ID3D12PipelineState> canvasParticles;
#ifndef BE_PROJECT_SPRITES
    Ref<ID3D12PipelineState> worldParticles;
#endif
#else
    static constexpr UINT contentBytes=constantBytes+instanceBytes;
#endif
#ifdef BE_PRESENTATION
    static constexpr UINT captionWidth=2048, captionHeight=256;
    static constexpr UINT captionOffset=(contentBytes+511)&~511u;
    static constexpr UINT streamBytes=captionOffset+captionWidth*captionHeight;
    static constexpr UINT presentationOffset=25*16;
    static constexpr DXGI_FORMAT captionFormat=DXGI_FORMAT_R8_UNORM;
#else
    static constexpr UINT streamBytes=contentBytes;
#endif
    static constexpr DXGI_FORMAT display=DXGI_FORMAT_B8G8R8A8_UNORM;
    static constexpr DXGI_FORMAT depthFormat=DXGI_FORMAT_D32_FLOAT;
    static constexpr DXGI_FORMAT rgba=DXGI_FORMAT_R8G8B8A8_UNORM;
    static constexpr float sceneClear[]={21.f/255,33.f/255,56.f/255,1};
    HWND window;
    bool verifying;
    Ref<IDXGIFactory4> factory;
    Ref<ID3D12Device> device;
    Ref<ID3D12CommandQueue> queue;
    Ref<ID3D12Fence> fence;
    struct Event {
        HANDLE value=CreateEventW(nullptr,FALSE,FALSE,nullptr);
        ~Event(){ if(value) CloseHandle(value); }
    } completed;
    UINT64 submitted{};
    struct Commands {
        Ref<ID3D12CommandAllocator> allocator;
        Ref<ID3D12GraphicsCommandList> list;
        UINT64 ticket{};
    };
#ifdef BE_PROFILE_IDS
    struct Timestamps {
        Ref<ID3D12QueryHeap> heap;
        Resource result;
        UINT64 frequency{}, generation{}, sequence{};
        bool tried{};
    };
#endif
    struct Slot {
        Commands cmd;
#ifdef BE_PROFILE_IDS
        Timestamps timer;
#endif
        Resource target, stream;
        BYTE* mapped{};
        D3D12_CPU_DESCRIPTOR_HANDLE rtv{}, srv{};
        D3D12_GPU_DESCRIPTOR_HANDLE gpuSrv{};
        // The game may retire an asset before this back buffer completes.
        Resource textureRef;
#ifdef BE_STATIC_TWO_TEXTURES
        Resource textureRefSecond;
#endif
        std::vector<Resource> pageRefs;
    } slots[frames];
    Commands transfer;
    Resource staging, z, readback;
    UINT64 stagingSize{};
    D3D12_PLACED_SUBRESOURCE_FOOTPRINT readLayout{};
    UINT64 readBytes{};
    Ref<ID3D12DescriptorHeap> rtvs, dsv, srvs;
    Ref<ID3D12RootSignature> root;
    Ref<ID3D12PipelineState> pipeline;
#ifdef BE_MSAA4
    // A single multisampled scene target is serialized on the direct queue;
    // resolve into the current single-sample swapchain buffer before HUD.
    static constexpr UINT viewCount=frames+1;
    Resource msaaColor;
    D3D12_CPU_DESCRIPTOR_HANDLE msaaRtv{};
#elif defined(BE_POST)
    // Like depth, scene color stays on the one direct queue. Its views never
    // change while a submission is in flight, unlike the per-slot asset SRVs.
    static constexpr UINT viewCount=frames+1;
    Resource sceneColor;
    D3D12_CPU_DESCRIPTOR_HANDLE sceneRtv{}, sceneSrv{};
    D3D12_GPU_DESCRIPTOR_HANDLE sceneGpuSrv{};
    Ref<ID3D12PipelineState> postPipeline;
#else
    static constexpr UINT viewCount=frames;
#endif
#ifdef BE_PRESENTATION
    static_assert(presentationOffset+16*4<=constantBytes,"presentation constant block exceeds CBV slice");
    static_assert(captionOffset%D3D12_TEXTURE_DATA_PLACEMENT_ALIGNMENT==0,"caption upload misaligned");
    static_assert(captionWidth%D3D12_TEXTURE_DATA_PITCH_ALIGNMENT==0,"caption rows misaligned");
    static constexpr UINT shaderViewCount=viewCount+1;
    Ref<ID3D12RootSignature> presentationRoot;
    Resource captionTexture;
    std::string captionText;
    UINT captionClientWidth{},captionClientHeight{};
    std::array<int32_t,4> captionBounds{};
    std::vector<BYTE> captionPixels;
    bool captionDirty=false;
#else
#ifdef BE_STATIC_TWO_TEXTURES
    static constexpr UINT shaderViewCount=frames*2;
#else
    static constexpr UINT shaderViewCount=viewCount;
#endif
#endif
    Ref<IDXGISwapChain3> swap;
    UINT width{}, height{};
    bool pendingSize{};
    struct Page {
        BeGeometryPage bounds{};
        Resource gpu;
        unsigned cold{};
    };
    struct Asset {
        Resource gpu;
        UINT bytes{}, layers{};
        std::vector<float> source;
        std::vector<Page> pages;
#ifdef BE_STATIC_TWO_TEXTURES
        Resource extraGpu;
#endif
    };
    std::map<unsigned,Asset> assets;
    unsigned serial{};

    void check(HRESULT hr, const char* op) const {
        if (SUCCEEDED(hr)) return;
        HRESULT reason=device ? device->GetDeviceRemovedReason() : S_OK;
        char msg[256]{};
        std::snprintf(msg,sizeof(msg),"Direct3D 12 %s failed: 0x%08lX (device 0x%08lX)",
                      op,static_cast<unsigned long>(hr),static_cast<unsigned long>(reason));
        if (FAILED(reason) || hr==DXGI_ERROR_DEVICE_REMOVED || hr==DXGI_ERROR_DEVICE_RESET ||
            hr==DXGI_ERROR_DEVICE_HUNG) throw DeviceLost(msg);
        throw std::runtime_error(msg);
    }
    void wait(UINT64 ticket) {
        if (!ticket) return;
        auto value=fence->GetCompletedValue();
        if (value<ticket) {
            check(fence->SetEventOnCompletion(ticket,completed.value),"SetEventOnCompletion");
            auto result=WaitForSingleObject(completed.value,5000);
            if (result!=WAIT_OBJECT_0) {
                check(device->GetDeviceRemovedReason(),"device lost");
                throw std::runtime_error(result==WAIT_TIMEOUT ?
                    "Direct3D 12 GPU fence timed out (5000 ms)" : "Direct3D 12 GPU wait failed");
            }
            value=fence->GetCompletedValue();
        }
        if (value==UINT64_MAX || value<ticket) {
            check(device->GetDeviceRemovedReason(),"device lost");
            throw std::runtime_error("Direct3D 12 invalid completion fence");
        }
    }
    void createCommands(Commands& c) {
        check(device->CreateCommandAllocator(D3D12_COMMAND_LIST_TYPE_DIRECT,IID_PPV_ARGS(&c.allocator)),"CreateCommandAllocator");
        check(device->CreateCommandList(0,D3D12_COMMAND_LIST_TYPE_DIRECT,c.allocator.Get(),nullptr,IID_PPV_ARGS(&c.list)),"CreateCommandList");
        check(c.list->Close(),"Close initial commands");
    }
    ID3D12GraphicsCommandList* begin(Commands& c, ID3D12PipelineState* state=nullptr) {
        wait(c.ticket);
        check(c.allocator->Reset(),"Reset allocator");
        check(c.list->Reset(c.allocator.Get(),state),"Reset list");
        return c.list.Get();
    }
    void execute(Commands& c) {
        check(c.list->Close(),"Close");
        ID3D12CommandList* commands[]={c.list.Get()};
        queue->ExecuteCommandLists(1,commands);
    }
    void signal(Commands& c) {
        check(queue->Signal(fence.Get(),submitted+1),"Signal");
        c.ticket=++submitted;
#ifdef BE_RECOVERY_PROBE
        // Exercise the normal fence check after submission, not a synthetic
        // exception before drawing. Private probes always wait for readback.
        if (removeAfterSignal) {
            Ref<ID3D12Device5> test;
            check(device.As(&test),"test ID3D12Device5");
            test->RemoveDevice();
            removeAfterSignal=false;
            wait(c.ticket);
            throw std::runtime_error("D3D12 removal did not invalidate the submission fence");
        }
#endif
    }
    static void transition(ID3D12GraphicsCommandList* list, ID3D12Resource* texture,
                           D3D12_RESOURCE_STATES before, D3D12_RESOURCE_STATES after) {
        D3D12_RESOURCE_BARRIER b{};
        b.Type=D3D12_RESOURCE_BARRIER_TYPE_TRANSITION;
        b.Transition={texture,D3D12_RESOURCE_BARRIER_ALL_SUBRESOURCES,before,after};
        list->ResourceBarrier(1,&b);
    }
    void selectDevice() {
        check(CreateDXGIFactory1(IID_PPV_ARGS(&factory)),"CreateDXGIFactory1");
        for (UINT i=0;;++i) {
            Ref<IDXGIAdapter1> adapter;
            auto hr=factory->EnumAdapters1(i,&adapter);
            if (hr==DXGI_ERROR_NOT_FOUND) break;
            check(hr,"EnumAdapters1");
            DXGI_ADAPTER_DESC1 info{};
            check(adapter->GetDesc1(&info),"GetDesc1");
            if (info.Flags & (DXGI_ADAPTER_FLAG_SOFTWARE|DXGI_ADAPTER_FLAG_REMOTE)) continue;
            if (FAILED(D3D12CreateDevice(adapter.Get(),D3D_FEATURE_LEVEL_12_0,IID_PPV_ARGS(&device)))) continue;
            if (verifying) {
                char name[520]{};
                if (!WideCharToMultiByte(CP_UTF8,0,info.Description,-1,name,sizeof(name),nullptr,nullptr))
                    throw std::runtime_error("Direct3D 12 adapter name unavailable");
                std::cerr << "D3D12 renderer: " << name << " hardware=1 featureLevel=12_0\n";
            }
            return;
        }
        throw std::runtime_error("Direct3D 12 requires a local hardware adapter supporting feature level 12_0");
    }
    static D3D12_SHADER_BYTECODE shader(WORD resource) {
        auto id=FindResourceW(nullptr,MAKEINTRESOURCEW(resource),MAKEINTRESOURCEW(10));
        auto size=id ? SizeofResource(nullptr,id) : 0;
        auto handle=size ? LoadResource(nullptr,id) : nullptr;
        auto data=handle ? LockResource(handle) : nullptr;
        if (!data || size<32 || std::memcmp(data,"DXBC",4)!=0)
            throw std::runtime_error("Missing or corrupt embedded D3D12 shader");
        return {data,size};
    }
    void createPipeline() {
        D3D12_DESCRIPTOR_RANGE table{D3D12_DESCRIPTOR_RANGE_TYPE_SRV,1,0,0,0};
#ifdef BE_STATIC_TWO_TEXTURES
        table.NumDescriptors=2;
#endif
        D3D12_ROOT_PARAMETER params[2]{};
        params[0].ParameterType=D3D12_ROOT_PARAMETER_TYPE_CBV;
        params[0].ShaderVisibility=D3D12_SHADER_VISIBILITY_ALL;
        params[1].ParameterType=D3D12_ROOT_PARAMETER_TYPE_DESCRIPTOR_TABLE;
        params[1].DescriptorTable={1,&table};
        params[1].ShaderVisibility=D3D12_SHADER_VISIBILITY_PIXEL;
        D3D12_STATIC_SAMPLER_DESC sampler{};
        sampler.Filter=D3D12_FILTER_MIN_MAG_MIP_LINEAR;
        sampler.AddressU=sampler.AddressV=sampler.AddressW=D3D12_TEXTURE_ADDRESS_MODE_WRAP;
        sampler.MaxAnisotropy=1;
        sampler.ComparisonFunc=D3D12_COMPARISON_FUNC_ALWAYS;
        sampler.ShaderVisibility=D3D12_SHADER_VISIBILITY_PIXEL;
        sampler.MaxLOD=D3D12_FLOAT32_MAX;
        D3D12_ROOT_SIGNATURE_DESC spec{2,params,1,&sampler,D3D12_ROOT_SIGNATURE_FLAG_ALLOW_INPUT_ASSEMBLER_INPUT_LAYOUT};
        Ref<ID3DBlob> packed;
        check(D3D12SerializeRootSignature(&spec,D3D_ROOT_SIGNATURE_VERSION_1,&packed,nullptr),"Serialize root");
        check(device->CreateRootSignature(0,packed->GetBufferPointer(),packed->GetBufferSize(),IID_PPV_ARGS(&root)),"CreateRootSignature");
        D3D12_GRAPHICS_PIPELINE_STATE_DESC p{};
        p.pRootSignature=root.Get();
        p.VS=shader(305);
        p.PS=shader(306);
        p.NumRenderTargets=1;
        p.RTVFormats[0]=display;
        p.SampleDesc.Count=1;
#ifdef BE_MSAA4
        D3D12_FEATURE_DATA_FORMAT_SUPPORT colorFormat{display};
        check(device->CheckFeatureSupport(D3D12_FEATURE_FORMAT_SUPPORT,&colorFormat,sizeof(colorFormat)),"query MSAA resolve support");
        if (!(colorFormat.Support1 & D3D12_FORMAT_SUPPORT1_MULTISAMPLE_RENDERTARGET) ||
            !(colorFormat.Support1 & D3D12_FORMAT_SUPPORT1_MULTISAMPLE_RESOLVE))
            throw std::runtime_error("Direct3D 12 MSAA rendering or resolve is unsupported for the scene color format");
        D3D12_FEATURE_DATA_MULTISAMPLE_QUALITY_LEVELS colorQuality{display,4,D3D12_MULTISAMPLE_QUALITY_LEVELS_FLAG_NONE,0};
        D3D12_FEATURE_DATA_MULTISAMPLE_QUALITY_LEVELS depthQuality{depthFormat,4,D3D12_MULTISAMPLE_QUALITY_LEVELS_FLAG_NONE,0};
        check(device->CheckFeatureSupport(D3D12_FEATURE_MULTISAMPLE_QUALITY_LEVELS,&colorQuality,sizeof(colorQuality)),"query MSAA color support");
        check(device->CheckFeatureSupport(D3D12_FEATURE_MULTISAMPLE_QUALITY_LEVELS,&depthQuality,sizeof(depthQuality)),"query MSAA depth support");
        if (!colorQuality.NumQualityLevels || !depthQuality.NumQualityLevels)
            throw std::runtime_error("Direct3D 12 4x MSAA is unsupported for the scene color or depth format");
        p.SampleDesc.Count=4;
        p.RasterizerState.MultisampleEnable=TRUE;
#endif
        p.SampleMask=UINT_MAX;
        p.PrimitiveTopologyType=D3D12_PRIMITIVE_TOPOLOGY_TYPE_TRIANGLE;
        p.RasterizerState.FillMode=D3D12_FILL_MODE_SOLID;
        p.RasterizerState.DepthClipEnable=TRUE;
        auto& blend=p.BlendState.RenderTarget[0];
        blend.RenderTargetWriteMask=D3D12_COLOR_WRITE_ENABLE_ALL;
        blend.BlendOp=blend.BlendOpAlpha=D3D12_BLEND_OP_ADD;
        blend.LogicOp=D3D12_LOGIC_OP_NOOP;
#if defined(BE_PROJECT_SPRITES) || defined(BE_PARTICLES)
        const D3D12_INPUT_ELEMENT_DESC instances[]={
            {"TEXCOORD",0,DXGI_FORMAT_R32G32B32A32_FLOAT,0,0,D3D12_INPUT_CLASSIFICATION_PER_INSTANCE_DATA,1},
            {"TEXCOORD",1,DXGI_FORMAT_R32G32B32A32_FLOAT,0,16,D3D12_INPUT_CLASSIFICATION_PER_INSTANCE_DATA,1}};
#endif
#ifdef BE_PROJECT_SPRITES
        p.InputLayout={instances,UINT(_countof(instances))};
        p.RasterizerState.CullMode=D3D12_CULL_MODE_NONE;
        blend.BlendEnable=TRUE;
        blend.SrcBlend=blend.SrcBlendAlpha=D3D12_BLEND_SRC_ALPHA;
        blend.DestBlend=blend.DestBlendAlpha=D3D12_BLEND_INV_SRC_ALPHA;
#else
        const D3D12_INPUT_ELEMENT_DESC elements[]={
            {"POSITION",0,DXGI_FORMAT_R32G32B32_FLOAT,0,0,D3D12_INPUT_CLASSIFICATION_PER_VERTEX_DATA,0},
            {"NORMAL",0,DXGI_FORMAT_R32G32B32_FLOAT,0,12,D3D12_INPUT_CLASSIFICATION_PER_VERTEX_DATA,0},
            {"COLOR",0,DXGI_FORMAT_R32_FLOAT,0,24,D3D12_INPUT_CLASSIFICATION_PER_VERTEX_DATA,0},
            {"TEXCOORD",0,DXGI_FORMAT_R32G32B32_FLOAT,0,28,D3D12_INPUT_CLASSIFICATION_PER_VERTEX_DATA,0},
            {"TEXCOORD",1,DXGI_FORMAT_R32_FLOAT,0,40,D3D12_INPUT_CLASSIFICATION_PER_VERTEX_DATA,0}};
        p.InputLayout={elements,UINT(_countof(elements))};
        p.RasterizerState.CullMode=D3D12_CULL_MODE_BACK;
        p.RasterizerState.FrontCounterClockwise=TRUE;
        blend.SrcBlend=blend.SrcBlendAlpha=D3D12_BLEND_ONE;
        blend.DestBlend=blend.DestBlendAlpha=D3D12_BLEND_ZERO;
        p.DSVFormat=depthFormat;
        p.DepthStencilState.DepthEnable=TRUE;
        p.DepthStencilState.DepthWriteMask=D3D12_DEPTH_WRITE_MASK_ALL;
        p.DepthStencilState.DepthFunc=D3D12_COMPARISON_FUNC_LESS;
#endif
        check(device->CreateGraphicsPipelineState(&p,IID_PPV_ARGS(&pipeline)),"CreateGraphicsPipelineState");
#ifdef BE_PARTICLES
        // Inherit the same render targets, root signature and triangle topology.
        p.VS=shader(307);
        p.PS=shader(308);
        p.InputLayout={instances,UINT(_countof(instances))};
        p.RasterizerState.CullMode=D3D12_CULL_MODE_NONE;
        blend.BlendEnable=TRUE;
        blend.SrcBlend=D3D12_BLEND_SRC_ALPHA;
        blend.SrcBlendAlpha=D3D12_BLEND_ONE;
        blend.DestBlend=blend.DestBlendAlpha=D3D12_BLEND_INV_SRC_ALPHA;
        p.DepthStencilState.DepthWriteMask=D3D12_DEPTH_WRITE_MASK_ZERO;
        p.DepthStencilState.DepthFunc=D3D12_COMPARISON_FUNC_LESS_EQUAL;
#ifndef BE_PROJECT_SPRITES
        check(device->CreateGraphicsPipelineState(&p,IID_PPV_ARGS(&worldParticles)),"Create world particle pipeline");
#endif
        p.DepthStencilState.DepthEnable=FALSE;
        check(device->CreateGraphicsPipelineState(&p,IID_PPV_ARGS(&canvasParticles)),"Create canvas particle pipeline");
#endif
#ifdef BE_POST
        // SV_VertexID generates a full-screen triangle; overwrite, don't blend.
#ifdef BE_PRESENTATION
        // Pair scene color and caption coverage only for this pipeline. The
        // ordinary material descriptor table retains its one-SRV contract.
        table.NumDescriptors=2;
        packed.Reset();
        check(D3D12SerializeRootSignature(&spec,D3D_ROOT_SIGNATURE_VERSION_1,&packed,nullptr),"Serialize presentation root");
        check(device->CreateRootSignature(0,packed->GetBufferPointer(),packed->GetBufferSize(),IID_PPV_ARGS(&presentationRoot)),
              "Create presentation root");
        p.pRootSignature=presentationRoot.Get();
#endif
        p.VS=shader(309);
        p.PS=shader(310);
        p.InputLayout={};
        p.RasterizerState.CullMode=D3D12_CULL_MODE_NONE;
        p.DSVFormat=DXGI_FORMAT_UNKNOWN;
        p.DepthStencilState={};
        blend.BlendEnable=FALSE;
        check(device->CreateGraphicsPipelineState(&p,IID_PPV_ARGS(&postPipeline)),"Create post pipeline");
#endif
    }
    Ref<ID3D12DescriptorHeap> heap(D3D12_DESCRIPTOR_HEAP_TYPE type, UINT count, bool visible=false) {
        D3D12_DESCRIPTOR_HEAP_DESC d{};
        d.Type=type; d.NumDescriptors=count;
        if (visible) d.Flags=D3D12_DESCRIPTOR_HEAP_FLAG_SHADER_VISIBLE;
        Ref<ID3D12DescriptorHeap> result;
        check(device->CreateDescriptorHeap(&d,IID_PPV_ARGS(&result)),"CreateDescriptorHeap");
        return result;
    }
    Resource allocate(const D3D12_RESOURCE_DESC& d, D3D12_HEAP_TYPE type, D3D12_RESOURCE_STATES state,
                      const D3D12_CLEAR_VALUE* clear=nullptr) {
        D3D12_HEAP_PROPERTIES properties{};
        properties.Type=type;
        properties.CreationNodeMask=properties.VisibleNodeMask=1;
        Resource out;
        auto hr=device->CreateCommittedResource(&properties,D3D12_HEAP_FLAG_NONE,&d,state,clear,IID_PPV_ARGS(&out));
        if (hr==E_OUTOFMEMORY) throw std::bad_alloc();
        check(hr,"CreateCommittedResource");
        return out;
    }
    Resource buffer(UINT64 bytes,D3D12_HEAP_TYPE type,D3D12_RESOURCE_STATES state) {
        D3D12_RESOURCE_DESC d{};
        d.Dimension=D3D12_RESOURCE_DIMENSION_BUFFER;
        d.Width=bytes; d.Height=1; d.DepthOrArraySize=1; d.MipLevels=1;
        d.SampleDesc.Count=1;
        d.Layout=D3D12_TEXTURE_LAYOUT_ROW_MAJOR;
        return allocate(d,type,state);
    }
#ifdef BE_PROFILE_IDS
    // Called only after begin() retired this slot's ordinary submission fence.
    // No extra signal/wait, polling or reads of the other in-flight buffer.
    ID3D12QueryHeap* prepareTimer(Timestamps& timer,BePerformanceStream* perf,UINT64 sequence) {
        if (!sequence) {
            // Drop pending labels even on a single-frame replay. Only the
            // retired slot's resources may be released on detach.
            for (auto& slot:slots) slot.timer.sequence=0;
            if (!perf && timer.tried) timer={};
            return nullptr;
        }
        if (!timer.tried || timer.generation!=perf->generation()) {
            timer={};
            timer.tried=true;
            timer.generation=perf->generation();
            D3D12_QUERY_HEAP_DESC desc{D3D12_QUERY_HEAP_TYPE_TIMESTAMP,2,0};
            if (FAILED(queue->GetTimestampFrequency(&timer.frequency)) || !timer.frequency ||
                FAILED(device->CreateQueryHeap(&desc,IID_PPV_ARGS(&timer.heap)))) return nullptr;
            try {
                timer.result=buffer(2*sizeof(UINT64),D3D12_HEAP_TYPE_READBACK,D3D12_RESOURCE_STATE_COPY_DEST);
            } catch (const DeviceLost&) { throw; }
              catch (const std::exception&) { timer.heap.Reset(); return nullptr; }
        }
        if (!timer.result) return nullptr;
        if (timer.sequence) {
            UINT64 pair[2]{};
            D3D12_RANGE range{0,sizeof(pair)}, noWrites{};
            void* data=nullptr;
            if (FAILED(timer.result->Map(0,&range,&data)) || !data) {
                timer.heap.Reset();
                timer.result.Reset();
                return nullptr;
            }
            std::memcpy(pair,data,sizeof(pair));
            timer.result->Unmap(0,&noWrites);
            if (pair[1]>pair[0]) {
                const double ns=double(pair[1]-pair[0])*1e9/double(timer.frequency);
                if (ns>=0.5 && ns < double(INT64_MAX)) perf->gpuSample(timer.sequence,UINT64(ns+0.5));
            }
            timer.sequence=0;
        }
        return timer.heap.Get();
    }
#endif
    static D3D12_RESOURCE_DESC textureDesc(UINT w,UINT h,UINT depth,DXGI_FORMAT format) {
        D3D12_RESOURCE_DESC d{};
        d.Dimension=D3D12_RESOURCE_DIMENSION_TEXTURE2D;
        d.Width=w; d.Height=h; d.DepthOrArraySize=UINT16(depth);
        d.Format=format;
        d.MipLevels=1; d.SampleDesc.Count=1;
        return d;
    }
    BYTE* mapWrite(ID3D12Resource* resource) {
        void* memory=nullptr;
        D3D12_RANGE empty{};
        check(resource->Map(0,&empty,&memory),"Map upload");
        return static_cast<BYTE*>(memory);
    }
#ifdef BE_PRESENTATION
    void updateCaption(const std::string& utf8,UINT w,UINT h) {
        if (utf8==captionText && w==captionClientWidth && h==captionClientHeight) return;
        captionText=utf8;
        captionClientWidth=w;
        captionClientHeight=h;
        captionBounds={};
        captionDirty=false;
        if (utf8.empty() || w<48 || h<48) return;
        if (utf8.size()>4096) throw std::runtime_error("Presentation caption exceeds UTF-8 limit");
        int len=MultiByteToWideChar(CP_UTF8,MB_ERR_INVALID_CHARS,utf8.data(),int(utf8.size()),nullptr,0);
        if (len<=0) throw std::runtime_error("Invalid UTF-8 presentation caption");
        std::wstring word(size_t(len),L'\0');
        if (MultiByteToWideChar(CP_UTF8,MB_ERR_INVALID_CHARS,utf8.data(),int(utf8.size()),word.data(),len)!=len)
            throw std::runtime_error("Cannot decode presentation caption");

        struct CaptionGDI {
            HDC dc=CreateCompatibleDC(nullptr);
            HBITMAP bitmap{};
            HFONT font{};
            HGDIOBJ oldBitmap{}, oldFont{};
            ~CaptionGDI() {
                if (oldFont && oldFont!=HGDI_ERROR) SelectObject(dc,oldFont);
                if (oldBitmap && oldBitmap!=HGDI_ERROR) SelectObject(dc,oldBitmap);
                if (bitmap) DeleteObject(bitmap);
                if (font) DeleteObject(font);
                if (dc) DeleteDC(dc);
            }
        } gdi;
        if (!gdi.dc) throw std::runtime_error("Cannot create presentation caption DC");
        int fontHeight=(std::clamp)(int(h/34),16,72);
        gdi.font=CreateFontW(-fontHeight,0,0,0,FW_SEMIBOLD,FALSE,FALSE,FALSE,DEFAULT_CHARSET,OUT_DEFAULT_PRECIS,
                           CLIP_DEFAULT_PRECIS,ANTIALIASED_QUALITY,DEFAULT_PITCH|FF_DONTCARE,L"Segoe UI");
        if (!gdi.font) throw std::runtime_error("Cannot create presentation caption font");
        gdi.oldFont=SelectObject(gdi.dc,gdi.font);
        if (!gdi.oldFont || gdi.oldFont==HGDI_ERROR) throw std::runtime_error("Cannot select presentation caption font");

        int padding=(std::max)(4,fontHeight/5);
        int maxWidth=(std::min)(int(captionWidth),int(w-w/10));
        int maxHeight=(std::min)(int(captionHeight),int(h/3));
        int textWidth=maxWidth-padding*2;
        int textHeight=maxHeight-padding*2;
        if (textWidth<1 || textHeight<1) return;
        RECT measured{0,0,textWidth,textHeight};
        constexpr UINT flags=DT_CENTER|DT_TOP|DT_WORDBREAK|DT_NOPREFIX|DT_EDITCONTROL;
        if (!DrawTextW(gdi.dc,word.data(),len,&measured,flags|DT_CALCRECT)) return;
        int boxWidth=(std::clamp)(int(measured.right-measured.left)+2*padding,2*padding+1,maxWidth);
        int boxHeight=(std::clamp)(int(measured.bottom-measured.top)+2*padding,2*padding+1,maxHeight);
        BITMAPINFO bitmap{};
        bitmap.bmiHeader.biSize=sizeof(BITMAPINFOHEADER);
        bitmap.bmiHeader.biWidth=boxWidth;
        bitmap.bmiHeader.biHeight=-boxHeight;
        bitmap.bmiHeader.biPlanes=1;
        bitmap.bmiHeader.biBitCount=32;
        bitmap.bmiHeader.biCompression=BI_RGB;
        void* surface=nullptr;
        gdi.bitmap=CreateDIBSection(gdi.dc,&bitmap,DIB_RGB_COLORS,&surface,nullptr,0);
        if (!gdi.bitmap || !surface) throw std::runtime_error("Cannot allocate presentation caption bitmap");
        gdi.oldBitmap=SelectObject(gdi.dc,gdi.bitmap);
        if (!gdi.oldBitmap || gdi.oldBitmap==HGDI_ERROR) throw std::runtime_error("Cannot select presentation caption bitmap");
        std::memset(surface,0,size_t(boxWidth)*boxHeight*4);
        SetTextColor(gdi.dc,RGB(255,255,255));
        SetBkMode(gdi.dc,TRANSPARENT);
        RECT rect{padding,padding,boxWidth-padding,boxHeight-padding};
        if (!DrawTextW(gdi.dc,word.data(),len,&rect,flags)) return;
        if (!GdiFlush()) throw std::runtime_error("Cannot flush presentation caption bitmap");

        if (captionPixels.empty()) captionPixels.resize(captionWidth*captionHeight);
        const auto* bgra=static_cast<const BYTE*>(surface);
        for (int row=0;row<boxHeight;++row) {
            for (int col=0;col<boxWidth;++col) captionPixels[size_t(row)*captionWidth+col]=bgra[(size_t(row)*boxWidth+col)*4];
        }
        captionBounds={(int(w)-boxWidth)/2,int(h)-boxHeight-(std::max)(8,int(h/20)),boxWidth,boxHeight};
        captionDirty=true;
    }
    void uploadCaption(ID3D12GraphicsCommandList* list,Slot& slot) {
        if (!captionDirty) return;
        const UINT w=UINT(captionBounds[2]),h=UINT(captionBounds[3]);
        for (UINT row=0;row<h;++row)
            std::memcpy(slot.mapped+captionOffset+row*captionWidth,captionPixels.data()+row*captionWidth,w);
        transition(list,captionTexture.Get(),D3D12_RESOURCE_STATE_PIXEL_SHADER_RESOURCE,D3D12_RESOURCE_STATE_COPY_DEST);
        D3D12_TEXTURE_COPY_LOCATION dest{},src{};
        dest.pResource=captionTexture.Get();
        dest.Type=D3D12_TEXTURE_COPY_TYPE_SUBRESOURCE_INDEX;
        src.pResource=slot.stream.Get();
        src.Type=D3D12_TEXTURE_COPY_TYPE_PLACED_FOOTPRINT;
        src.PlacedFootprint.Offset=captionOffset;
        src.PlacedFootprint.Footprint={captionFormat,w,h,1,captionWidth};
        list->CopyTextureRegion(&dest,0,0,0,&src,nullptr);
        transition(list,captionTexture.Get(),D3D12_RESOURCE_STATE_COPY_DEST,D3D12_RESOURCE_STATE_PIXEL_SHADER_RESOURCE);
        captionDirty=false;
    }
    void bindPresentation(Slot& slot,const BePresentationFrame* frame,UINT w,UINT h) {
        std::array<int32_t,16> params{};
        bool dramatic=frame && frame->active && !frame->finished;
        static const std::string empty;
        updateCaption(dramatic ? frame->caption : empty,w,h);
        if (frame && frame->active) {
            std::copy_n(std::data(frame->grade)+1,8,params.begin());
            params[8]=1;
            params[9]=frame->grade[0];
            if (dramatic) {
                params[10]=int32_t(frame->fadeColor);
                params[11]=frame->fadeOpacity;
            }
        }
        std::copy(captionBounds.begin(),captionBounds.end(),params.begin()+12);
        std::memcpy(slot.mapped+presentationOffset,params.data(),sizeof(params));
    }
#endif
    BYTE* stage(UINT64 bytes) {
        // Separate transfer lane is reused only after its synchronous fence.
        if (stagingSize<bytes) {
            auto larger=buffer(bytes,D3D12_HEAP_TYPE_UPLOAD,D3D12_RESOURCE_STATE_GENERIC_READ);
            staging=std::move(larger);
            stagingSize=bytes;
        }
        return mapWrite(staging.Get());
    }
    unsigned publish(Asset asset) {
        do { ++serial; } while (!serial || assets.count(serial));
        assets.emplace(serial,std::move(asset));
        return serial;
    }
    void resize(UINT w,UINT h) {
        if (w==width && h==height) return;
        if (swap) {
            // All old images must be idle and unreferenced before ResizeBuffers.
            wait(submitted);
            for (auto& slot:slots) slot.target.Reset();
#ifdef BE_POST
            sceneColor.Reset();
#endif
#ifdef BE_MSAA4
            msaaColor.Reset();
#endif
            z.Reset();
            readback.Reset();
            check(swap->ResizeBuffers(frames,w,h,display,0),"ResizeBuffers");
        } else {
            DXGI_SWAP_CHAIN_DESC1 d{};
            d.Width=w; d.Height=h;
            d.Format=display;
            d.SampleDesc.Count=1;
            d.BufferUsage=DXGI_USAGE_RENDER_TARGET_OUTPUT;
            d.BufferCount=frames;
            d.SwapEffect=DXGI_SWAP_EFFECT_FLIP_DISCARD;
            d.Scaling=DXGI_SCALING_STRETCH;
            d.AlphaMode=DXGI_ALPHA_MODE_IGNORE;
            Ref<IDXGISwapChain1> chain;
            check(factory->CreateSwapChainForHwnd(queue.Get(),window,&d,nullptr,nullptr,&chain),"CreateSwapChainForHwnd");
            check(chain.As(&swap),"IDXGISwapChain3");
            check(factory->MakeWindowAssociation(window,DXGI_MWA_NO_ALT_ENTER),"MakeWindowAssociation");
        }
        for (UINT i=0;i<frames;++i) {
            Slot& slot=slots[i];
            check(swap->GetBuffer(i,IID_PPV_ARGS(&slot.target)),"GetBuffer");
            device->CreateRenderTargetView(slot.target.Get(),nullptr,slot.rtv);
        }
#ifdef BE_MSAA4
        auto ms=textureDesc(w,h,1,display);
        ms.SampleDesc.Count=4;
        ms.Flags=D3D12_RESOURCE_FLAG_ALLOW_RENDER_TARGET;
        D3D12_CLEAR_VALUE msClear{};
        msClear.Format=display;
        std::memcpy(msClear.Color,sceneClear,sizeof(sceneClear));
        msaaColor=allocate(ms,D3D12_HEAP_TYPE_DEFAULT,D3D12_RESOURCE_STATE_RENDER_TARGET,&msClear);
#ifdef BE_TEST_MSAA_TELEMETRY
        std::cerr<<"TEST_MSAA_COLOR samples="<<msaaColor->GetDesc().SampleDesc.Count<<"\n";
#endif
        D3D12_RENDER_TARGET_VIEW_DESC msView{};
        msView.Format=display;
        msView.ViewDimension=D3D12_RTV_DIMENSION_TEXTURE2DMS;
        device->CreateRenderTargetView(msaaColor.Get(),&msView,msaaRtv);
#endif
#ifdef BE_POST
        auto color=textureDesc(w,h,1,display);
        color.Flags=D3D12_RESOURCE_FLAG_ALLOW_RENDER_TARGET;
        D3D12_CLEAR_VALUE optimized{};
        optimized.Format=display;
        std::memcpy(optimized.Color,sceneClear,sizeof(sceneClear));
        sceneColor=allocate(color,D3D12_HEAP_TYPE_DEFAULT,D3D12_RESOURCE_STATE_RENDER_TARGET,&optimized);
        device->CreateRenderTargetView(sceneColor.Get(),nullptr,sceneRtv);
        device->CreateShaderResourceView(sceneColor.Get(),nullptr,sceneSrv);
#endif
#ifndef BE_PROJECT_SPRITES
        auto d=textureDesc(w,h,1,depthFormat);
#ifdef BE_MSAA4
        d.SampleDesc.Count=4;
#endif
        d.Flags=D3D12_RESOURCE_FLAG_ALLOW_DEPTH_STENCIL;
        D3D12_CLEAR_VALUE clear{};
        clear.Format=depthFormat;
        clear.DepthStencil.Depth=1.0f;
        z=allocate(d,D3D12_HEAP_TYPE_DEFAULT,D3D12_RESOURCE_STATE_DEPTH_WRITE,&clear);
#if defined(BE_MSAA4) && defined(BE_TEST_MSAA_TELEMETRY)
        std::cerr<<"TEST_MSAA_DEPTH samples="<<z->GetDesc().SampleDesc.Count<<"\n";
#endif
#ifdef BE_MSAA4
        D3D12_DEPTH_STENCIL_VIEW_DESC msDepth{};
        msDepth.Format=depthFormat;
        msDepth.ViewDimension=D3D12_DSV_DIMENSION_TEXTURE2DMS;
        device->CreateDepthStencilView(z.Get(),&msDepth,dsv->GetCPUDescriptorHandleForHeapStart());
#else
        device->CreateDepthStencilView(z.Get(),nullptr,dsv->GetCPUDescriptorHandleForHeapStart());
#endif
#endif
        width=w; height=h;
        pendingSize=true;
    }
    void copyFrame(ID3D12GraphicsCommandList* list, ID3D12Resource* target) {
        if (!readback) {
            auto d=target->GetDesc();
            device->GetCopyableFootprints(&d,0,1,0,&readLayout,nullptr,nullptr,&readBytes);
            if (!readBytes || readBytes==UINT64_MAX || readLayout.Footprint.RowPitch<width*4)
                throw std::runtime_error("Direct3D 12 invalid readback layout");
            readback=buffer(readBytes,D3D12_HEAP_TYPE_READBACK,D3D12_RESOURCE_STATE_COPY_DEST);
        }
        transition(list,target,D3D12_RESOURCE_STATE_RENDER_TARGET,D3D12_RESOURCE_STATE_COPY_SOURCE);
        D3D12_TEXTURE_COPY_LOCATION dest{}, src{};
        dest.pResource=readback.Get();
        dest.Type=D3D12_TEXTURE_COPY_TYPE_PLACED_FOOTPRINT;
        dest.PlacedFootprint=readLayout;
        src.pResource=target;
        src.Type=D3D12_TEXTURE_COPY_TYPE_SUBRESOURCE_INDEX;
        list->CopyTextureRegion(&dest,0,0,0,&src,nullptr);
        transition(list,target,D3D12_RESOURCE_STATE_COPY_SOURCE,D3D12_RESOURCE_STATE_PRESENT);
    }
    void readFrame(void* pixels) {
        void* mapped=nullptr;
        D3D12_RANGE requested{0,SIZE_T(readBytes)};
        check(readback->Map(0,&requested,&mapped),"Map readback");
        auto base=static_cast<const BYTE*>(mapped)+readLayout.Offset;
        auto dst=static_cast<BYTE*>(pixels);
        for (size_t y=0;y<height;++y)
            std::memcpy(dst+(height-1-y)*width*4,base+y*readLayout.Footprint.RowPitch,width*4);
        D3D12_RANGE none{};
        readback->Unmap(0,&none);
    }
public:
#ifdef BE_RECOVERY_PROBE
    bool removeAfterSignal=false;
#endif
    BeD3D12(HWND hwnd,bool probe):window(hwnd),verifying(probe) {
        if (!completed.value) throw std::runtime_error("Direct3D 12 fence event unavailable");
        selectDevice();
        D3D12_COMMAND_QUEUE_DESC d{};
        d.Type=D3D12_COMMAND_LIST_TYPE_DIRECT;
        check(device->CreateCommandQueue(&d,IID_PPV_ARGS(&queue)),"CreateCommandQueue");
        check(device->CreateFence(0,D3D12_FENCE_FLAG_NONE,IID_PPV_ARGS(&fence)),"CreateFence");
        createPipeline();
        createCommands(transfer);
        rtvs=heap(D3D12_DESCRIPTOR_HEAP_TYPE_RTV,viewCount);
#ifndef BE_PROJECT_SPRITES
        dsv=heap(D3D12_DESCRIPTOR_HEAP_TYPE_DSV,1);
#endif
#ifdef BE_PRESENTATION
        srvs=heap(D3D12_DESCRIPTOR_HEAP_TYPE_CBV_SRV_UAV,shaderViewCount,true);
#else
        srvs=heap(D3D12_DESCRIPTOR_HEAP_TYPE_CBV_SRV_UAV,shaderViewCount,true);
#endif
        auto rt=rtvs->GetCPUDescriptorHandleForHeapStart();
        auto cpu=srvs->GetCPUDescriptorHandleForHeapStart();
        auto gpu=srvs->GetGPUDescriptorHandleForHeapStart();
        const UINT rtStep=device->GetDescriptorHandleIncrementSize(D3D12_DESCRIPTOR_HEAP_TYPE_RTV);
        const UINT srvStep=device->GetDescriptorHandleIncrementSize(D3D12_DESCRIPTOR_HEAP_TYPE_CBV_SRV_UAV);
        for (auto& slot:slots) {
            createCommands(slot.cmd);
            slot.rtv=rt; slot.srv=cpu; slot.gpuSrv=gpu;
            rt.ptr+=rtStep; cpu.ptr+=srvStep; gpu.ptr+=srvStep;
#ifdef BE_STATIC_TWO_TEXTURES
            cpu.ptr+=srvStep; gpu.ptr+=srvStep;
#endif
            slot.stream=buffer(streamBytes,D3D12_HEAP_TYPE_UPLOAD,D3D12_RESOURCE_STATE_GENERIC_READ);
            slot.mapped=mapWrite(slot.stream.Get());
        }
#ifdef BE_MSAA4
        msaaRtv=rt;
#endif
#ifdef BE_POST
        sceneRtv=rt; sceneSrv=cpu; sceneGpuSrv=gpu;
#endif
#ifdef BE_PRESENTATION
        cpu.ptr+=srvStep; // t1 follows sceneColor (t0) in the post table.
        auto coverage=textureDesc(captionWidth,captionHeight,1,captionFormat);
        captionTexture=allocate(coverage,D3D12_HEAP_TYPE_DEFAULT,D3D12_RESOURCE_STATE_PIXEL_SHADER_RESOURCE);
        device->CreateShaderResourceView(captionTexture.Get(),nullptr,cpu);
#endif
    }
    BeD3D12(const BeD3D12&)=delete;
    BeD3D12& operator=(const BeD3D12&)=delete;
    ~BeD3D12() {
        try { wait(submitted); } catch (...) {} // Never throw on device-loss teardown.
        for (auto& slot:slots) if (slot.mapped) slot.stream->Unmap(0,nullptr);
    }
    void drop(unsigned id) { if (id) assets.erase(id); }

    static bool validTexture(unsigned w,unsigned h,unsigned layers,const BYTE* pixels,bool wide=false) {
#ifdef BE_STATIC_TWO_TEXTURES
        if (wide && layers!=1) return false;
#else
        if (wide) return false;
#endif
        const unsigned axis=wide ? 4096u : 2048u;
        const unsigned pixelMax=wide ? 8388608u : 4194304u;
        return pixels && w && h && layers && w<=axis && h<=axis && layers<=64 && w*h<=pixelMax/layers;
    }
    static bool validMesh(const float* data,size_t bytes) {
        return data && bytes && bytes%132==0 && bytes<=1048576*132;
    }
    unsigned texture(unsigned w,unsigned h,unsigned layers,const BYTE* pixels,bool bc7=false,bool wide=false) try {
        if ((wide && bc7) || !validTexture(w,h,layers,pixels,wide)) return 0;
        auto desc=textureDesc(w,h,layers,bc7 ? DXGI_FORMAT_BC7_UNORM : rgba);
        const UINT rows=bc7 ? (h+3)/4 : h;
        const UINT rowBytes=bc7 ? ((w+3)/4)*16 : w*4;
        auto tex=allocate(desc,D3D12_HEAP_TYPE_DEFAULT,D3D12_RESOURCE_STATE_COPY_DEST);
        D3D12_PLACED_SUBRESOURCE_FOOTPRINT layout[64]{};
        UINT64 bytes{};
        device->GetCopyableFootprints(&desc,0,layers,0,layout,nullptr,nullptr,&bytes);
        if (!bytes || bytes==UINT64_MAX) return 0;
        BYTE* mapped=stage(bytes);
        for (UINT i=0;i<layers;++i) {
            BYTE* base=mapped+layout[i].Offset;
            for (UINT y=0;y<rows;++y) {
                std::memcpy(base+y*layout[i].Footprint.RowPitch,pixels,rowBytes);
                pixels+=rowBytes;
            }
        }
        staging->Unmap(0,nullptr);
        auto list=begin(transfer);
        for (UINT i=0;i<layers;++i) {
            D3D12_TEXTURE_COPY_LOCATION dst{}, src{};
            dst.pResource=tex.Get();
            dst.Type=D3D12_TEXTURE_COPY_TYPE_SUBRESOURCE_INDEX;
            dst.SubresourceIndex=i;
            src.pResource=staging.Get();
            src.Type=D3D12_TEXTURE_COPY_TYPE_PLACED_FOOTPRINT;
            src.PlacedFootprint=layout[i];
            list->CopyTextureRegion(&dst,0,0,0,&src,nullptr);
        }
        transition(list,tex.Get(),D3D12_RESOURCE_STATE_COPY_DEST,D3D12_RESOURCE_STATE_PIXEL_SHADER_RESOURCE);
        rhi.sync([&]{ execute(transfer); signal(transfer); });
        wait(transfer.ticket);
        return publish({std::move(tex),0,layers,{},{}});
    } catch (const std::bad_alloc&) { return 0; }

#ifdef BE_STATIC_TWO_TEXTURES
    unsigned textureSet(unsigned w0,unsigned h0,const BYTE* p0,unsigned w1,unsigned h1,const BYTE* p1) {
        if (!validTexture(w0,h0,1,p0,true) || !validTexture(w1,h1,1,p1,true) ||
            uint64_t(w0)*h0+uint64_t(w1)*h1>12582912ull) return 0;
        const auto a=texture(w0,h0,1,p0,false,true);
        if (!a) return 0;
        const auto b=texture(w1,h1,1,p1,false,true);
        if (!b) { drop(a); return 0; }
        auto first=assets.find(a), second=assets.find(b);
        if (first==assets.end() || second==assets.end()) { drop(a); drop(b); return 0; }
        first->second.extraGpu=second->second.gpu;
        first->second.layers=2;
        assets.erase(second);
        return a;
    }
#endif

    unsigned mesh(const float* data,size_t bytes) try {
        if (!validMesh(data,bytes)) return 0;
        Asset asset{};
        asset.bytes=UINT(bytes);
        asset.source.assign(data,data+bytes/4);
        for(UINT i=0;i<bytes/44;i+=BE_PAGE_VERTICES) {
            UINT n=UINT(bytes/44)-i;
            if(n>BE_PAGE_VERTICES) n=BE_PAGE_VERTICES;
            asset.pages.push_back({beGeometryPage(data+i*11,n),{},0});
        }
        return publish(std::move(asset));
    } catch (const std::bad_alloc&) { return 0; }

    bool draw(int w,int h,unsigned textureId,unsigned meshId,int count,const float* constants96,
              const float* instancesOrNull,void* bgraBottomUpOrNull
#ifdef BE_PARTICLES
              ,const BeParticleBatch& fx
#endif
#ifdef BE_PROFILE_IDS
              ,BePerformanceStream* perf
#endif
              ,float indirect=0
#ifdef BE_PRESENTATION
              ,const BePresentationFrame* presentation=nullptr
#endif
              ) {
        if (w<=0 || h<=0 || (!verifying && IsIconic(window))) return false;
#ifdef BE_PROFILE_IDS
        const bool mainPass=!perf || perf->drawMain();
#ifdef BE_PARTICLES
        const bool particlePass=!perf || perf->drawParticles();
#endif
        const UINT64 sequence=perf && !perf->replaying() ? perf->nextSequence() : 0;
#else
        constexpr bool mainPass=true,particlePass=true;
#endif
#ifdef BE_PARTICLES
        if (fx.count>sizeof(fx.data)/particleStride)
            throw std::runtime_error("Direct3D 12 invalid particle batch");
#endif
        auto textureIt=assets.find(textureId);
        if (!constants96 || count<=0 || textureIt==assets.end() || !textureIt->second.layers)
            throw std::runtime_error("Direct3D 12 invalid frame binding");
#ifdef BE_PROJECT_SPRITES
        if (meshId || !instancesOrNull || count>1024)
            throw std::runtime_error("Direct3D 12 invalid sprite batch");
#else
        auto meshIt=assets.find(meshId);
        if (instancesOrNull || meshIt==assets.end() || !meshIt->second.bytes ||
            size_t(count)*44!=meshIt->second.bytes)
            throw std::runtime_error("Direct3D 12 invalid triangle batch");
#endif
        resize(UINT(w),UINT(h));
        Slot& slot=slots[swap->GetCurrentBackBufferIndex()];
        auto list=begin(slot.cmd,pipeline.Get());
        slot.pageRefs.clear(); // begin waited for the previous use of this slot.
#ifdef BE_PROFILE_IDS
        auto* timestamps=prepareTimer(slot.timer,perf,sequence);
#endif
        // A frame owns its descriptors and mapped slice until the fence retires.
        const auto& tex=textureIt->second;
#ifdef BE_STATIC_TWO_TEXTURES
        if (!tex.gpu || !tex.extraGpu || tex.layers!=2)
            throw std::runtime_error("Static two-layer texture unavailable");
        if (slot.textureRef.Get()!=tex.gpu.Get() || slot.textureRefSecond.Get()!=tex.extraGpu.Get()) {
            slot.textureRef=tex.gpu; slot.textureRefSecond=tex.extraGpu;
            D3D12_SHADER_RESOURCE_VIEW_DESC srv{};
            srv.Format=tex.gpu->GetDesc().Format;
            srv.ViewDimension=D3D12_SRV_DIMENSION_TEXTURE2D;
            srv.Shader4ComponentMapping=D3D12_DEFAULT_SHADER_4_COMPONENT_MAPPING;
            srv.Texture2D.MipLevels=1;
            device->CreateShaderResourceView(slot.textureRef.Get(),&srv,slot.srv);
            auto next=slot.srv;
            next.ptr+=device->GetDescriptorHandleIncrementSize(D3D12_DESCRIPTOR_HEAP_TYPE_CBV_SRV_UAV);
            device->CreateShaderResourceView(slot.textureRefSecond.Get(),&srv,next);
        }
#else
        if (slot.textureRef.Get()!=tex.gpu.Get()) {
            slot.textureRef=tex.gpu;
            D3D12_SHADER_RESOURCE_VIEW_DESC srv{};
            srv.Format=tex.gpu->GetDesc().Format;
            srv.ViewDimension=D3D12_SRV_DIMENSION_TEXTURE2DARRAY;
            srv.Shader4ComponentMapping=D3D12_DEFAULT_SHADER_4_COMPONENT_MAPPING;
            srv.Texture2DArray.MipLevels=1;
            srv.Texture2DArray.ArraySize=tex.layers;
            device->CreateShaderResourceView(slot.textureRef.Get(),&srv,slot.srv);
        }
#endif
        std::memcpy(slot.mapped,constants96,96*sizeof(float));
        std::memcpy(slot.mapped+96*sizeof(float),&indirect,sizeof(float));
        ID3D12DescriptorHeap* heaps[]={srvs.Get()};
        list->SetDescriptorHeaps(1,heaps);
        list->SetGraphicsRootSignature(root.Get());
        auto address=slot.stream->GetGPUVirtualAddress();
        list->SetGraphicsRootConstantBufferView(0,address);
        list->SetGraphicsRootDescriptorTable(1,slot.gpuSrv);
        D3D12_VIEWPORT vp{0,0,float(w),float(h),0,1};
        D3D12_RECT scissor{0,0,w,h};
        list->RSSetViewports(1,&vp);
        list->RSSetScissorRects(1,&scissor);
        auto target=slot.target.Get();
        transition(list,target,D3D12_RESOURCE_STATE_PRESENT,D3D12_RESOURCE_STATE_RENDER_TARGET);
        auto color=slot.rtv;
#ifdef BE_MSAA4
        color=msaaRtv;
#endif
#ifdef BE_POST
#ifdef BE_PROFILE_IDS
        const bool postPass=!perf || perf->drawPost();
#else
        constexpr bool postPass=true;
#endif
        // Earlier debugger stages must go straight to the back buffer.
        if (postPass) color=sceneRtv;
#endif
#ifdef BE_PROFILE_IDS
        if (timestamps) list->EndQuery(timestamps,D3D12_QUERY_TYPE_TIMESTAMP,0);
#endif
        list->ClearRenderTargetView(color,sceneClear,0,nullptr);
        list->IASetPrimitiveTopology(D3D_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
#ifdef BE_PROJECT_SPRITES
        list->OMSetRenderTargets(1,&color,FALSE,nullptr);
        if (mainPass) {
            std::memcpy(slot.mapped+constantBytes,instancesOrNull,count*32);
            D3D12_VERTEX_BUFFER_VIEW vb{address+constantBytes,UINT(count*32),32};
            list->IASetVertexBuffers(0,1,&vb);
            list->DrawInstanced(6,count,0,0);
        }
#else
        auto depth=dsv->GetCPUDescriptorHandleForHeapStart();
        list->OMSetRenderTargets(1,&color,FALSE,&depth);
        list->ClearDepthStencilView(depth,D3D12_CLEAR_FLAG_DEPTH,1.0f,0,0,nullptr);
        if (mainPass) {
            auto& asset=meshIt->second;
            size_t offset=0;
            for(auto& page:asset.pages) {
                UINT bytes=page.bounds.count*44;
                if(bePageVisible(page.bounds,constants96,constants96+24,constants96[21],constants96[93],
                                 constants96[22],constants96[92])) {
                    if(!page.gpu) {
                        auto upload=buffer(bytes,D3D12_HEAP_TYPE_UPLOAD,D3D12_RESOURCE_STATE_GENERIC_READ);
                        std::memcpy(mapWrite(upload.Get()),asset.source.data()+offset,bytes);
                        upload->Unmap(0,nullptr);
                        page.gpu=buffer(bytes,D3D12_HEAP_TYPE_DEFAULT,D3D12_RESOURCE_STATE_COPY_DEST);
                        list->CopyBufferRegion(page.gpu.Get(),0,upload.Get(),0,bytes);
                        transition(list,page.gpu.Get(),D3D12_RESOURCE_STATE_COPY_DEST,D3D12_RESOURCE_STATE_VERTEX_AND_CONSTANT_BUFFER);
                        slot.pageRefs.push_back(std::move(upload));
                    }
                    page.cold=0;
                    slot.pageRefs.push_back(page.gpu);
                    D3D12_VERTEX_BUFFER_VIEW vb{page.gpu->GetGPUVirtualAddress(),bytes,44};
                    list->IASetVertexBuffers(0,1,&vb);
                    list->DrawInstanced(page.bounds.count,1,0,0);
                } else if(page.gpu && ++page.cold>=BE_PAGE_GRACE) page.gpu.Reset();
                offset+=bytes/4;
            }
        }
#endif
#ifdef BE_PARTICLES
        if (particlePass && fx.count) {
            const UINT bytes=fx.count*particleStride;
            std::memcpy(slot.mapped+particleOffset,fx.data,bytes);
            D3D12_VERTEX_BUFFER_VIEW particles{address+particleOffset,bytes,particleStride};
            list->IASetVertexBuffers(0,1,&particles);
#ifdef BE_PROJECT_SPRITES
            list->SetPipelineState(canvasParticles.Get()); // sprites have no depth attachment
#else
            list->SetPipelineState(fx.canvas ? canvasParticles.Get() : worldParticles.Get());
#endif
            list->DrawInstanced(6,fx.count,0,0);
#ifdef BE_PROFILE_IDS
            if (perf) perf->particleBatch(fx);
#endif
        }
#endif
#ifdef BE_POST
        if (postPass) {
#ifdef BE_PRESENTATION
            bindPresentation(slot,presentation,UINT(w),UINT(h));
            uploadCaption(list,slot);
#endif
            list->OMSetRenderTargets(1,&slot.rtv,FALSE,nullptr);
            transition(list,sceneColor.Get(),D3D12_RESOURCE_STATE_RENDER_TARGET,D3D12_RESOURCE_STATE_PIXEL_SHADER_RESOURCE);
            list->SetPipelineState(postPipeline.Get());
#ifdef BE_PRESENTATION
            list->SetGraphicsRootSignature(presentationRoot.Get());
            list->SetGraphicsRootConstantBufferView(0,address);
#endif
            list->SetGraphicsRootDescriptorTable(1,sceneGpuSrv);
            list->DrawInstanced(3,1,0,0);
            transition(list,sceneColor.Get(),D3D12_RESOURCE_STATE_PIXEL_SHADER_RESOURCE,D3D12_RESOURCE_STATE_RENDER_TARGET);
        }
#endif
#ifdef BE_MSAA4
        transition(list,msaaColor.Get(),D3D12_RESOURCE_STATE_RENDER_TARGET,D3D12_RESOURCE_STATE_RESOLVE_SOURCE);
        transition(list,target,D3D12_RESOURCE_STATE_RENDER_TARGET,D3D12_RESOURCE_STATE_RESOLVE_DEST);
        list->ResolveSubresource(target,0,msaaColor.Get(),0,display);
        transition(list,target,D3D12_RESOURCE_STATE_RESOLVE_DEST,D3D12_RESOURCE_STATE_RENDER_TARGET);
        transition(list,msaaColor.Get(),D3D12_RESOURCE_STATE_RESOLVE_SOURCE,D3D12_RESOURCE_STATE_RENDER_TARGET);
#endif
#ifdef BE_PROFILE_IDS
        if (timestamps) {
            list->EndQuery(timestamps,D3D12_QUERY_TYPE_TIMESTAMP,1);
            list->ResolveQueryData(timestamps,D3D12_QUERY_TYPE_TIMESTAMP,0,2,slot.timer.result.Get(),0);
        }
#endif
#ifdef BE_PLAYER_HUD
        if(hud) hud->record(list,slot.rtv);
#endif
        if (bgraBottomUpOrNull) copyFrame(list,target);
        else transition(list,target,D3D12_RESOURCE_STATE_RENDER_TARGET,D3D12_RESOURCE_STATE_PRESENT);
        // Keep DXGI Present on the message owner. Queue execution and
        // retirement are handed off in order before reusing this slot.
        rhi.sync([&]{ execute(slot.cmd); });
#ifdef BE_PROFILE_IDS
        if (perf) perf->presentStart=std::chrono::steady_clock::now();
#endif
        auto present=swap->Present(verifying ? 0 : 1,0);
#ifdef BE_PROFILE_IDS
        if (perf) perf->presentEnd=std::chrono::steady_clock::now();
#endif
        rhi.sync([&]{ signal(slot.cmd); });
        check(present,"Present");
#ifdef BE_PROFILE_IDS
        // Never label an occluded frame or an attempt lost before Signal.
        if (timestamps && present==S_OK) slot.timer.sequence=sequence;
#endif
#ifndef BE_FRAME_COUNT
        // At most one fixed diagnostic per new size. Do not record an
        // occlusion status as a present; no extra fence waits or readbacks.
        if (pendingSize && present==S_OK && !verifying) {
            playerJournal.record("d3d12-present",int(width*65536u+height));
            pendingSize=false;
        }
#endif
        if (bgraBottomUpOrNull) {
            wait(slot.cmd.ticket);
            readFrame(bgraBottomUpOrNull);
        }
#ifdef BE_FRAME_COUNT
        else wait(slot.cmd.ticket);
#endif
        return present==S_OK;
    }
};
'@
