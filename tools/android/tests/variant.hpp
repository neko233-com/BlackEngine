// Included only by the offline, temporary MuMu probe. The APK linker loads
// the second signed module via DT_NEEDED. No executable files are read by us.
#pragma once
#include <android/log.h>
#include <array>

struct BEProbeModule {
    void (*destroy)(void*);
    int32_t (*frame)(void*, int32_t, int32_t, float*);
    int32_t (*speed)(void*, int32_t);
    int32_t (*snapshot)(void*, unsigned char*, int32_t);
    void* (*restore)(const unsigned char*, int32_t);
#if BE_PROJECT_SPRITES
    int32_t (*sprites)(void*, int32_t, int32_t, float*);
#endif
};

static const BEProbeModule local = {BEGameDestroy, BEGameFrame, BEGameSpeed, BEGameSnapshot, BEGameRestore,
#if BE_PROJECT_SPRITES
    BEGameSprites
#endif
};

#ifdef BE_PROBE_FOREIGN
extern "C" __attribute__((visibility("default"))) const BEProbeModule* BEProbeForeign() {
    try {
        static std::once_flag initialized;
        std::call_once(initialized, [] {
            w_register_interfaces();
            w_register_readonly_fields();
            w_init_globals();
        });
        return &local;
    } catch (...) { return nullptr; }
}
#else
extern "C" const BEProbeModule* BEProbeForeign();

namespace probe {
struct Session {
    const BEProbeModule* owner;
    void* state;
    int ticks = 0, phase = 0;
    ~Session() { owner->destroy(state); }

    bool migrate(const BEProbeModule* target, bool corrupt, float* poses) {
        if (!target) return false;
        int n = owner->snapshot(state,nullptr,0);
        if (n < 74 || n > 4194304) return false;
        std::vector<unsigned char> bytes(n), check(n);
        if (owner->snapshot(state,bytes.data(),n) != n) return false;
        if (corrupt) bytes.back() ^= 1;
        std::unique_ptr<void,void(*)(void*)> candidate(target->restore(bytes.data(),n),target->destroy);
        if (corrupt) {
            bytes.back() ^= 1;
            if (candidate || owner->snapshot(state,check.data(),n) != n || bytes != check) return false;
            __android_log_print(ANDROID_LOG_INFO,"BlackEngine",
                "BEVariant rejected corrupt bytes=%d unchanged=1 ticks=%d score=%g",n,ticks,poses[1]);
            return true;
        }
        // Prove the complete session round-trips before sampling the new function.
        if (!candidate || target->snapshot(candidate.get(),check.data(),n) != n || bytes != check) return false;
        float out[68];
        if (!target->frame(candidate.get(),0,0,out)) return false;
        const int delta = target == &local ? -700 : 700;
        for (int i=0;i<68;++i) {
            if (out[i] != poses[i] + (i==1 ? delta : 0)) return false;
        }
#if BE_PROJECT_SPRITES
        std::array<float,8192> batch;
        if (target->sprites(candidate.get(),1920,1080,batch.data()) <= 0) return false;
#endif
        owner->destroy(state);
        state = candidate.release();
        owner = target;
        __android_log_print(ANDROID_LOG_INFO,"BlackEngine",
            "BEVariant accepted delta=%d bytes=%d exact=1 ticks=%d score=%g->%g x=%g",
            delta,n,ticks,poses[1],out[1],out[4]);
        std::memcpy(poses,out,sizeof(out));
        return true;
    }
};

static void* create() {
    auto* s = new (std::nothrow) Session{&local, nullptr};
    if (!s) return nullptr;
    s->state = BEGameCreate();
    if (s->state) return s;
    delete s;
    return nullptr;
}
static int frame(void* token,int ticks,int buttons,float* poses) {
    auto& s = *static_cast<Session*>(token);
    if (!s.owner->frame(s.state,ticks,buttons,poses)) return 0;
    s.ticks += ticks;
    if (s.phase < 3 && s.ticks >= 360 + 180*s.phase) {
        const int phase = s.phase++;
        bool ok = false;
        try { ok = s.migrate(phase == 0 ? BEProbeForeign() : &local, phase == 1, poses); }
        catch (...) { /* preserve the old module */ }
        if (!ok) __android_log_print(ANDROID_LOG_ERROR,"BlackEngine","BEVariant failed phase=%d",phase);
    }
    return 1;
}
static int speed(void* token,int value) {
    auto& s = *static_cast<Session*>(token);
    return s.owner->speed(s.state,value);
}
#if BE_PROJECT_SPRITES
static int sprites(void* token,int width,int height,float* data) {
    auto& s = *static_cast<Session*>(token);
    return s.owner->sprites(s.state,width,height,data);
}
#define BEGameSprites probe::sprites
#endif
} // namespace probe

#define BEGameCreate probe::create
#define BEGameDestroy(token) delete static_cast<probe::Session*>(token)
#define BEGameFrame probe::frame
#define BEGameSpeed probe::speed
#endif
