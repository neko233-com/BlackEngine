# Per-session Windows telemetry. Appended before the selected presentation adapter.
param([Parameter(Mandatory)][string]$Unit)
$ErrorActionPreference='Stop'
Add-Content -LiteralPath $Unit -Encoding ascii -Value @'

#ifdef BE_PROFILE_IDS
#include <psapi.h>
#include <vector>
#include <memory>
#pragma comment(lib,"psapi.lib")

// Perf v1: one publisher on the window thread. Never consume data from the
// mapping, including the sequence number: all indices come from local state.
class BePerformanceStream {
    using Clock=std::chrono::steady_clock;
    using Time=Clock::time_point;
    static constexpr int capacity=256;
    struct Header {
        LONG64 magic,pid,capacity,stride,latest,reserved[3];
    };
    struct Sample {
        LONG64 intervalUs,hostUs,simUs,prepareUs,drawUs,presentUs,privateKiB;
        LONG64 width,height,flags,mainVertices,particleInstances,tick,gpuSourceId,gpuNs;
    };
    struct Slot { LONG64 seq; Sample sample; };
    struct Ring { Header header; Slot slots[capacity]; };
    static_assert(sizeof(Header)==64 && sizeof(Slot)==128 && alignof(Slot)==8);
    static constexpr LONG64 backendFlags=0
#ifdef BE_D3D12
        | 1
#endif
#ifdef BE_PROJECT_SPRITES
        | 2
#endif
#ifdef BE_POST
        | 8
#endif
        ;

    // Retain draw inputs only, never pixels or references to mutable game memory.
    struct Snapshot {
        LONG64 id=0;
        int width,height,count;
        unsigned map,mesh,meshVersion,textureVersion;
        int commits;
        float constants[96];
        float indirect=0;
        std::vector<float> instances;
#ifdef BE_PARTICLES
        std::vector<float> fx;
        bool canvas;
#endif
    };
    std::unique_ptr<Snapshot[]> history;
#ifdef BE_PARTICLES
    std::unique_ptr<BeParticleBatch> scratch;
#endif
    uint64_t epoch=0;
    LONG64 gpuSource=0,gpuTime=0;
    int stage=0;
    HANDLE mapping=nullptr;
    Ring* ring=nullptr;
    bool attempted=false;
    LONG64 latest=0,privateKiB=0,vertices=0,particles=0;
    bool canvas=false;
    Time previous{},nextMemory{},drawStart{};
    static LONG64 us(Time end,Time begin) {
        return std::chrono::duration_cast<std::chrono::microseconds>(end-begin).count();
    }
public:
    Time hostStart{},simStart{},prepareStart{},presentStart{},presentEnd{};
    LONG64 ticks=0;
    BePerformanceStream()=default;
    BePerformanceStream(const BePerformanceStream&)=delete;
    BePerformanceStream& operator=(const BePerformanceStream&)=delete;
    ~BePerformanceStream() { detach(); }
    bool active() const { return ring!=nullptr; }
    uint64_t generation() const { return epoch; }
    uint64_t nextSequence() const { return latest+1; }
    bool replaying() const { return stage!=0; }
    bool drawPost() const { return !stage || stage==4 || stage==6; }
    bool drawMain() const { return stage!=1; }
    bool drawParticles() const { return !stage || stage>=3; }
    void gpuSample(uint64_t seq,uint64_t ns) {
        if (!seq || seq>uint64_t(latest) || uint64_t(latest)-seq>=capacity-1 ||
            !ns || ns>60000000000ULL || stage || !ring) return;
        gpuSource=LONG64(seq);
        gpuTime=LONG64(ns);
    }
    void remember(int w,int h,unsigned map,unsigned mesh,int count,const float* constants,
                  const float* instances,int commits,unsigned meshVersion,unsigned textureVersion
#ifdef BE_PARTICLES
                  ,const BeParticleBatch& fx
#endif
                  ,float indirect=0) {
        if (!history) return;
        auto& f=history[latest%capacity];
        f.id=0;
        f.width=w; f.height=h; f.map=map; f.mesh=mesh; f.count=count;
        f.commits=commits; f.meshVersion=meshVersion; f.textureVersion=textureVersion;
        f.indirect=indirect;
        std::memcpy(f.constants,constants,sizeof(f.constants));
        try {
            if (instances) f.instances.assign(instances,instances+count*8);
#ifdef BE_PARTICLES
            f.canvas=fx.canvas;
            f.fx.assign(fx.data,fx.data+fx.count*8);
#endif
            f.id=latest+1;
        } catch (const std::bad_alloc&) { history.reset(); }
    }
    template<class GPU>
    bool replay(GPU& gpu,LONG64 id,int pass,int w,int h,unsigned map,unsigned mesh,
                int commits,unsigned meshVersion,unsigned textureVersion) {
        if (!history || id<1 || id>latest || latest-id>=capacity || pass<1 || (pass>4 && pass!=6)) return false;
#ifndef BE_POST
        if (pass==6) return false;
#endif
        const auto& f=history[(id-1)%capacity];
        if (f.id!=id || w!=f.width || h!=f.height || map!=f.map || mesh!=f.mesh ||
            commits!=f.commits || meshVersion!=f.meshVersion || textureVersion!=f.textureVersion) return false;
#ifdef BE_PARTICLES
        if (!scratch || (pass==3 && f.fx.empty())) return false;
        scratch->count=unsigned(f.fx.size()/8);
        scratch->canvas=f.canvas;
        if (!f.fx.empty()) std::memcpy(scratch->data,f.fx.data(),f.fx.size()*sizeof(float));
#else
        if (pass==3) return false;
#endif
        stage=pass;
        bool ok=gpu.draw(w,h,map,mesh,f.count,f.constants,
                         f.instances.empty()?nullptr:f.instances.data(),nullptr
#ifdef BE_PARTICLES
                         ,*scratch
#endif
                         ,this
#ifdef BE_D3D12
                         ,f.indirect
#endif
                         );
        stage=0;
        previous=Time{};
        gpuSource=gpuTime=0;
        return ok;
    }
    void attach() {
        if (attempted) return;
        attempted=true;
        wchar_t name[64]{};
        DWORD pid=GetCurrentProcessId();
        swprintf_s(name,L"Local\\BlackEngine.Perf.1.%lu",pid);
        SetLastError(ERROR_SUCCESS);
        HANDLE file=CreateFileMappingW(INVALID_HANDLE_VALUE,nullptr,PAGE_READWRITE,0,sizeof(Ring),name);
        if (!file) return;
        if (GetLastError()!=ERROR_ALREADY_EXISTS)
            ring=static_cast<Ring*>(MapViewOfFile(file,FILE_MAP_WRITE,0,0,sizeof(Ring)));
        if (!ring) { CloseHandle(file); return; }
        mapping=file;
        ++epoch;
        previous=Time{};
        gpuSource=gpuTime=0;
        history.reset(new(std::nothrow) Snapshot[capacity]);
#ifdef BE_PARTICLES
        scratch.reset(new(std::nothrow) BeParticleBatch);
#endif
        latest=ticks=privateKiB=0;
        nextMemory=Time{};
        // A new page-file mapping starts zeroed. Publish the magic last.
        ring->header.pid=pid;
        ring->header.capacity=capacity;
        ring->header.stride=sizeof(Slot);
        InterlockedExchange64(&ring->header.magic,0x42455031);
        hostStart=Clock::now();
    }
    void detach() {
        attempted=false;
        if (!ring) return;
        InterlockedExchange64(&ring->header.magic,0);
        history.reset();
#ifdef BE_PARTICLES
        scratch.reset();
#endif
        UnmapViewOfFile(ring);
        CloseHandle(mapping);
        ring=nullptr;
        mapping=nullptr;
    }
    void beginDraw(int count) {
        drawStart=Clock::now();
#ifdef BE_PROJECT_SPRITES
        vertices=6LL*count;
#else
        vertices=count;
#endif
        particles=0;
        canvas=false;
    }
#ifdef BE_PARTICLES
    void particleBatch(const BeParticleBatch& fx) {
        particles=fx.count;
        canvas=fx.count && fx.canvas;
    }
#endif
    void publish(int w,int h) {
        if (!latest || presentEnd>=nextMemory) {
            PROCESS_MEMORY_COUNTERS_EX stats{};
            privateKiB=GetProcessMemoryInfo(GetCurrentProcess(),
                reinterpret_cast<PROCESS_MEMORY_COUNTERS*>(&stats),sizeof(stats)) ? stats.PrivateUsage/1024 : 0;
            nextMemory=presentEnd+std::chrono::milliseconds(500);
        }
        auto& slot=ring->slots[latest%capacity];
        const LONG64 n=++latest;
        InterlockedExchange64(&slot.seq,-n);
        slot.sample={previous==Time{} ? 0 : us(presentEnd,previous),us(simStart,hostStart),
            us(prepareStart,simStart),us(drawStart,prepareStart),us(presentStart,drawStart),
            us(presentEnd,presentStart),privateKiB,w,h,backendFlags | (canvas ? 4 : 0),
            vertices,particles,ticks,gpuSource,gpuTime};
        gpuSource=gpuTime=0;
        InterlockedExchange64(&slot.seq,n);
        InterlockedExchange64(&ring->header.latest,n);
        previous=presentEnd;
    }
};
#endif
'@
