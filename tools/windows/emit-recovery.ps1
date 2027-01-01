# Keep game-facing handles independent of one D3D12 device's lifetime.
param([Parameter(Mandatory)][string]$Unit)
$ErrorActionPreference='Stop'
Add-Content -LiteralPath $Unit -Encoding utf8NoBOM -Value @'

#include <memory>
#include <utility>
#include <vector>
#include <string>

class BePresentation {
    struct Saved {
        unsigned handle=0,w=0,h=0,layers=0;
        bool bc7=false,wide=false;
        std::vector<float> vertices;
        std::vector<BYTE> pixels;
        unsigned upload(BeD3D12& gpu) const {
            return layers ? gpu.texture(w,h,layers,pixels.data(),bc7,wide)
                          : gpu.mesh(vertices.data(),vertices.size()*sizeof(float));
        }
    };
    HWND window;
    bool verifying, recovered=false;
    std::unique_ptr<BeD3D12> device;
    std::map<unsigned,Saved> live;
    unsigned serial=0, recoveries=0;
    ULONGLONG times[2]{};
#ifdef BE_RECOVERY_PROBE
    std::string target;
    unsigned occurrence=0, seen=0;
#endif

    void rebuild(const char* stage,const char* error) {
        const auto now=GetTickCount64();
        if (recoveries>=2 && now-times[recoveries%2]<30000)
            throw std::runtime_error("two removals already recovered in 30 seconds");
        times[recoveries%2]=now;
        ++recoveries;
        // DXGI allows only one flip swapchain per HWND. No gameplay callbacks
        // or file access between discarding the old device and retrying.
        device.reset();
        device=std::make_unique<BeD3D12>(window,verifying);
        size_t restored=0;
        for (auto& pair:live) {
            auto& item=pair.second;
            if (!item.handle) continue; // pending upload is retried by invoke
            item.handle=item.upload(*device);
            if (!item.handle) throw std::runtime_error("could not restore a live GPU resource");
            ++restored;
        }
        recovered=true;
        playerJournal.record("d3d12-recovered",int(recoveries),reinterpret_cast<const unsigned char*>(error));
        if (verifying) std::cerr<<"D3D12 recovery="<<recoveries<<" stage="<<stage
            <<" resources="<<restored<<" "<<error<<std::endl;
    }

    template<class Fn> unsigned invoke(const char* stage,Fn action) {
#ifdef BE_RECOVERY_PROBE
        const bool repeat=target=="repeat" && !std::strcmp(stage,"draw");
        const bool burst=target=="burst" && !std::strcmp(stage,"draw");
        const bool inject=(target==stage || repeat || burst) && (++seen==occurrence ||
                          (burst && seen>occurrence && seen-occurrence<=2));
#endif
        try {
#ifdef BE_RECOVERY_PROBE
            if (inject) device->removeAfterSignal=true;
#endif
            return action();
        } catch (const BeD3D12::DeviceLost& loss) {
            try {
                rebuild(stage,loss.what());
#ifdef BE_RECOVERY_PROBE
                if (inject && repeat) device->removeAfterSignal=true;
#endif
                return action();
            } catch (const std::exception& retry) {
                playerJournal.record("d3d12-recovery-failed",int(recoveries));
                throw std::runtime_error(std::string("D3D12 recovery exhausted: ")+loss.what()+"; "+retry.what());
            }
        }
    }

    unsigned save(Saved&& item) {
        if (serial==UINT_MAX) throw std::runtime_error("D3D12 logical handles exhausted");
        const auto id=++serial;
        auto& saved=live.emplace(id,std::move(item)).first->second;
        saved.handle=invoke(saved.layers?"texture":"mesh",[&]{ return saved.upload(*device); });
        if (!saved.handle) { live.erase(id); return 0; }
        return id;
    }
    void release(unsigned id) {
        if (!id) return;
        auto it=live.find(id);
        if (it==live.end()) return;
        device->drop(it->second.handle);
        live.erase(it);
    }
public:
#ifdef BE_PLAYER_HUD
    BeHud hud;
#endif
    BePresentation(HWND win,bool probe):window(win),verifying(probe),device(std::make_unique<BeD3D12>(win,probe)) {
#ifdef BE_RECOVERY_PROBE
        char config[64]{},name[16]{},extra{};
        auto n=GetEnvironmentVariableA("BE_TEST_DX_LOSS",config,sizeof(config));
        if (n) {
            if (n>=sizeof(config) || std::sscanf(config,"%15[a-z]:%u%c",name,&occurrence,&extra)!=2 || !occurrence)
                throw std::runtime_error("invalid D3D12 removal probe");
            target=name;
        }
#endif
    }
    bool takeRecovered() { return std::exchange(recovered,false); }
    void dropMesh(unsigned id) { release(id); }
    void dropTexture(unsigned id) { release(id); }
    void restoreTexture(unsigned) {} // descriptors are bound at draw time
    bool bind(unsigned meshId,unsigned textureId,const float*) const {
        if (!textureId || !live.at(textureId).layers) return false;
#ifdef BE_PROJECT_SPRITES
        return !meshId;
#else
        return meshId && !live.at(meshId).layers;
#endif
    }
    unsigned texture(unsigned w,unsigned h,unsigned layers,const BYTE* pixels,bool bc7=false,bool wide=false) try {
        if ((wide && bc7) || !BeD3D12::validTexture(w,h,layers,pixels,wide)) return 0;
        Saved item;
        item.w=w; item.h=h; item.layers=layers;
        item.bc7=bc7; item.wide=wide;
        item.pixels.assign(pixels,pixels+layers*(bc7 ? ((w+3)/4)*((h+3)/4)*16 : w*h*4));
        return save(std::move(item));
    } catch (const std::bad_alloc&) { return 0; }
    unsigned mesh(const float* data,size_t bytes) try {
        if (!BeD3D12::validMesh(data,bytes)) return 0;
        Saved item;
        item.vertices.assign(data,data+bytes/sizeof(float));
        return save(std::move(item));
    } catch (const std::bad_alloc&) { return 0; }
    bool draw(int w,int h,unsigned textureId,unsigned meshId,int count,const float* constants,
              const float* instances,void* capture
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
#ifdef BE_PROFILE_IDS
        // A recovery retry belongs to the same frame; charge its wait to draw.
        if (perf) perf->beginDraw(count);
#endif
        return invoke("draw",[&] {
#ifdef BE_PLAYER_HUD
            device->hud=&hud;
#endif
            return device->draw(w,h,live.at(textureId).handle,meshId?live.at(meshId).handle:0,
                         count,constants,instances,capture
#ifdef BE_PARTICLES
                         ,fx
#endif
#ifdef BE_PROFILE_IDS
                         ,perf
#endif
                         ,indirect
#ifdef BE_PRESENTATION
                         ,presentation
#endif
                         );
        })!=0;
    }
};
'@
