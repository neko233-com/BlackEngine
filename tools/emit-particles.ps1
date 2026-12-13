# Appended only to project builds with an enabled Wang emitter.
param([Parameter(Mandatory)][string]$Unit)
$ErrorActionPreference='Stop'
Add-Content -LiteralPath $Unit -Encoding utf8NoBOM -Value @'

#define BE_PARTICLES 1
#include <algorithm>
#include <memory>
#include <cmath>
#include <cstring>

struct BeParticleBatch {
    unsigned count=0;
    bool canvas=false;
    float data[4096*8];
};

// The simulation, scheduling and random sequence stay exclusively in Wang.
// All native adapters consume the same sorted clip-space billboard instances.
struct BePlayerParticles {
    struct Item {
        float instance[8];
        float depth;
        unsigned order;
    };
    BeParticleBatch batch;
    Item sorted[4096];
    int32_t settings[10]{};
    WValue world;
    int64_t tick=0;
    bool dirty=true;
    float last[96]{};
    unsigned active=0;
    static const int32_t* defaults() {
        static const auto values=[] {
            auto v=fn_m0__project_vfx_defaults({});
            if (!v.arr || v.arr->size()!=10) throw std::runtime_error("Invalid emitter defaults");
            std::vector<int32_t> out;
            for (const auto& item:*v.arr) out.push_back(int32_t(item.i));
            return out;
        }();
        return values.data();
    }
    bool matches(const int32_t* next) const {
        return !std::memcmp(settings,next ? next : defaults(),sizeof(settings));
    }
    WValue create() const {
        auto i=[](int32_t n){return WValue::integer(n);};
        auto w=fn_m0__project_vfx_create({i(settings[1]),i(settings[2]),i(settings[3]),i(settings[4]),
            i(settings[5]),i(settings[6]),i(settings[7]),i(settings[8]),i(settings[9])});
        if (!w.obj) throw std::runtime_error("Invalid particle start");
        return w;
    }
    explicit BePlayerParticles(const int32_t* next=nullptr) {
        std::memcpy(settings,next ? next : defaults(),sizeof(settings));
        const auto* v=settings;
        static constexpr int32_t lo[]={0,0,1,1,1,1,-1000000,-1000000,-1000000,0};
        static constexpr int32_t hi[]={1,1,2147483646,4096,3600,3600,1000000,1000000,1000000,16777215};
        for (int j=0;j<10;++j) if (v[j]<lo[j] || v[j]>hi[j]) throw std::runtime_error("Invalid emitter settings");
#ifdef BE_PROJECT_SPRITES
        if (!v[1]) throw std::runtime_error("2D particles require Canvas");
#endif
        batch.canvas=v[1]!=0;
        world=create();
    }
    void advance(int ticks,unsigned mask,int speed) {
        if (!ticks || !settings[0]) return;
        dirty=true;
        if (mask&128) {
            world=create();
            tick=0;
        } else {
            tick=fn_m0__project_vfx_advance({world,WValue::integer(ticks),WValue::integer(speed)}).i;
            if (tick<0) throw std::runtime_error("Particle tick out of range");
        }
    }
    void project(const float* c) {
        auto stream=fn_m0__project_vfx_draw({world});
        if (!stream.arr || stream.arr->size()%7 || stream.arr->size()>4096*7)
            throw std::runtime_error("Invalid particle stream length");
        active=unsigned(stream.arr->size()/7);
        batch.count=0;
        float s=std::sin(c[24]),co=std::cos(c[24]);
        // VP is column-major. The norm of row 1 is the vertical projection
        // scale, independent of world-space camera pitch and translation.
        float fy=std::sqrt(c[1]*c[1]+c[5]*c[5]+c[9]*c[9]);
        float fit=c[93]>0 ? c[93] : 1.f;
        for (unsigned i=0;i<active;++i) {
            float a[7];
            for (unsigned j=0;j<7;++j) {
                const auto& v=(*stream.arr)[i*7+j];
                if (!v.is_number() || !std::isfinite(v.number()) || std::abs(v.number())>1e10)
                    throw std::runtime_error("Invalid particle value");
                a[j]=float(v.number());
            }
            if (a[0]!=float(batch.canvas) || a[4]<=0 || a[5]<0 || a[5]>16777215 ||
                std::floor(a[5])!=a[5] || a[6]<0 || a[6]>1)
                throw std::runtime_error("Invalid particle style");
            auto& item=sorted[batch.count];
            auto p=item.instance;
            if (batch.canvas) {
                p[0]=2*a[1]/c[94]; p[1]=-2*a[2]/c[95]; p[2]=0; p[3]=1;
                p[4]=(std::max)(1.f,a[4])/c[94]; p[5]=(std::max)(1.f,a[4])/c[95];
            } else {
                float x=co*a[1]+s*a[3],z=co*a[3]-s*a[1];
                for (int k=0;k<4;k++) p[k]=c[k]*x+c[4+k]*a[2]+c[8+k]*z+c[12+k];
                if (p[3]<=0 || p[2]<-p[3] || p[2]>p[3]) continue;
                p[0]*=c[21]*fit; p[1]*=fit;
                p[5]=(std::max)(p[3]/c[95],a[4]*0.5f*fy*fit);
                p[4]=p[5]*c[21];
            }
            if (std::abs(p[0])>p[3]+p[4] || std::abs(p[1])>p[3]+p[5]) continue;
            p[6]=a[5]; p[7]=a[6];
            item.depth=p[2]/p[3];
            item.order=i;
            ++batch.count;
        }
        if (!batch.canvas) std::sort(sorted,sorted+batch.count,[](const Item& a,const Item& b){
            return a.depth==b.depth ? a.order<b.order : a.depth>b.depth;
        });
        for (unsigned i=0;i<batch.count;++i)
            std::memcpy(batch.data+i*8,sorted[i].instance,sizeof(sorted[i].instance));
    }
    const BeParticleBatch& prepare(const float* c,bool trace) {
        if (!settings[0]) return batch;
        if (dirty || std::memcmp(last,c,sizeof(last))) {
            project(c);
            std::memcpy(last,c,sizeof(last));
            dirty=false;
        }
        if (trace) std::cerr<<"VFX tick="<<tick<<" active="<<active<<" canvas="<<int(batch.canvas)
                            <<" hash="<<fn_m0__project_vfx_hash({world}).i<<"\n";
        return batch;
    }
};
'@
