# ABI adapter for the same native batch as the Windows player. Only emitted
# into an AOT unit that contains the validated Wang effect wrappers.
param([Parameter(Mandatory)][string]$Unit,[string]$Bridge)
$ErrorActionPreference='Stop'
foreach ($function in 'create','defaults','advance','draw','hash','canvas') {
    if (!(Select-String -LiteralPath $Unit -SimpleMatch "static WValue fn_m0__project_vfx_$function(" -Quiet)) {
        throw "Missing particle entry: $function"
    }
}
if ($Bridge) {
    Add-Content -LiteralPath $Bridge -Encoding utf8NoBOM -Value @'
#ifdef __cplusplus
extern "C" {
#endif
int32_t BEParticlesMode(void);
void *BEParticlesCreate(void);
void *BEParticlesCandidate(void *fx, const int32_t *ten);
int32_t BEParticlesSpace(void *fx);
void BEParticlesDestroy(void *fx);
int32_t BEParticlesAdvance(void *fx, int32_t ticks, int32_t buttons, int32_t speed, float frame);
int32_t BEParticlesDraw(void *fx, const float *vp, int32_t width, int32_t height, float yaw, float *out32768);
int64_t BEParticlesTick(void *fx);
int64_t BEParticlesHash(void *fx);
#ifdef __cplusplus
}
#endif
'@
}
& "$PSScriptRoot/emit-particles.ps1" -Unit $Unit
Add-Content -LiteralPath $Unit -Encoding utf8NoBOM -Value @'

// A handle is owned by one gameplay session, not by the transient graphics
// context. Keep the previous sprite counter separate from presentation time.
struct BeMobileParticles : BePlayerParticles {
    using BePlayerParticles::BePlayerParticles;
    double previousFrame=0;
};
extern "C" void* BEParticlesCandidate(void* fx,const int32_t* ten) {
    if (!fx) return nullptr;
    try {
        auto& p=*static_cast<BeMobileParticles*>(fx);
        if (p.matches(ten)) return fx;
        auto* candidate=new BeMobileParticles(ten);
        candidate->previousFrame=p.previousFrame;
        return candidate;
    } catch (...) { return nullptr; }
}
extern "C" int32_t BEParticlesSpace(void* fx) {
    if (!fx) return -1;
    auto& p=*static_cast<BeMobileParticles*>(fx);
    return p.settings[0] ? 1+p.settings[1] : 0;
}
extern "C" int32_t BEParticlesMode(void) {
    try { return fn_m0__project_vfx_canvas({}).i ? 2 : 1; }
    catch (...) { return -1; }
}
extern "C" void* BEParticlesCreate(void) {
    try { return new BeMobileParticles(); }
    catch (...) { return nullptr; }
}
extern "C" void BEParticlesDestroy(void* fx) {
    delete static_cast<BeMobileParticles*>(fx);
}
extern "C" int32_t BEParticlesAdvance(void* fx,int32_t ticks,int32_t buttons,int32_t speed,float frame) {
    if (!fx || ticks<0 || ticks>8 || buttons<0 || buttons>255 || speed<0 || speed>4 ||
        !std::isfinite(frame)) return 0;
    try {
        auto& p=*static_cast<BeMobileParticles*>(fx);
#ifdef BE_PROJECT_SPRITES
        // Gameplay already applied speed. Upgrade, death and menu selection
        // may consume fewer steps than the host requested, including zero.
        if (frame<0 || std::floor(frame)!=frame) return 0;
        if (ticks && (buttons&128)) p.advance(1,128,1);
        else if (ticks) {
            const double delta=double(frame)-p.previousFrame;
            if (delta<0 || delta>ticks*4) return 0;
            p.advance(int(delta),0,1);
        }
        p.previousFrame=frame;
#else
        p.advance(ticks,unsigned(buttons),speed);
#endif
        return 1;
    } catch (...) { return 0; }
}
extern "C" int32_t BEParticlesDraw(void* fx,const float* vp,int32_t width,int32_t height,float yaw,float* out32768) {
    if (!fx || !vp || !out32768 || width<=0 || height<=0 || !std::isfinite(yaw)) return -1;
    try {
        auto& p=*static_cast<BeMobileParticles*>(fx);
        if (!p.settings[0]) return 0;
        // Only feed the camera when the effect needs it. A sprite game has
        // no scene camera, and changing its frame number is not a camera pan.
        float c[96]{};
        c[21]=float(height)/width;
        c[93]=(std::min)(1.f,float(width)/height);
        c[94]=float(width);
        c[95]=float(height);
        if (!p.batch.canvas) {
            for (int i=0;i<16;++i) {
                if (!std::isfinite(vp[i]) || std::abs(vp[i])>1e10f) return -1;
                c[i]=vp[i];
            }
            c[24]=yaw;
        }
        const auto& batch=p.prepare(c,false);
        std::memcpy(out32768,batch.data,batch.count*8*sizeof(float));
        return int32_t(batch.count);
    } catch (...) { return -1; }
}
extern "C" int64_t BEParticlesTick(void* fx) {
    return fx ? static_cast<BeMobileParticles*>(fx)->tick : -1;
}
extern "C" int64_t BEParticlesHash(void* fx) {
    if (!fx) return -1;
    try { return fn_m0__project_vfx_hash({static_cast<BeMobileParticles*>(fx)->world}).i; }
    catch (...) { return -1; }
}
'@
