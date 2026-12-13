// Offline A/B preview only. Both modules are linked into the signed APK.
// The GL thread alone owns the token; no Wang objects cross allocators.
#pragma once
#include <cmath>
#include <memory>
#include <mutex>
#include <vector>

namespace be_comparison {
struct Module {
    decltype(&BEGameDestroy) destroy;
    decltype(&BEGameFrame) frame;
    decltype(&BEGameSpeed) speed;
    decltype(&BEGameSnapshot) snapshot;
    decltype(&BEGameRestore) restore;
#if BE_PROJECT_SPRITES
    decltype(&BEGameSprites) sprites;
#endif
};

static const Module local = {
    BEGameDestroy, BEGameFrame, BEGameSpeed, BEGameSnapshot, BEGameRestore,
#if BE_PROJECT_SPRITES
    BEGameSprites
#endif
};
} // namespace be_comparison

#ifdef BE_PROBE_FOREIGN
extern "C" __attribute__((visibility("default")))
const be_comparison::Module* BEComparisonForeign() {
    try {
        static std::once_flag initialized;
        std::call_once(initialized, [] {
            w_register_interfaces();
            w_register_readonly_fields();
            w_init_globals();
        });
        return &be_comparison::local;
    } catch (...) { return nullptr; }
}
#else
#include <android/log.h>
#include <jni.h>
extern "C" const be_comparison::Module* BEComparisonForeign();

namespace be_comparison {
using Game = std::unique_ptr<void, decltype(&BEGameDestroy)>;
struct Session {
    const Module* owner;
    Game state;

    const char* migrate(const Module* next, JNIEnv* env, int width, int height, jfloatArray poses) {
        if (!next) return "initialize";
        const int n = owner->snapshot(state.get(), nullptr, 0);
        if (n < 74 || n > be_snapshot::Limit) return "size";
        std::vector<unsigned char> bytes(n), check(n);
        if (owner->snapshot(state.get(), bytes.data(), n) != n) return "snapshot";

        Game trial(next->restore(bytes.data(), n), next->destroy);
        if (!trial || next->snapshot(trial.get(), check.data(), n) != n || bytes != check)
            return "roundtrip";
        float out[68];
        if (next->frame(trial.get(), 0, 0, out) != 1) return "frame";
        for (float value : out) if (!std::isfinite(value)) return "pose";
#if BE_PROJECT_SPRITES
        // BEGameSprites validates each field before copying into this scratch batch.
        float batch[8192];
        const int count = next->sprites(trial.get(), width, height, batch);
        if (count < 1 || count > 1024) return "sprites";
#endif
        // Even zero-tick calls can mutate Session. Restore the original BES1
        // (including speed and pending inputs), not the sampled trial state.
        trial.reset();
        Game clean(next->restore(bytes.data(), n), next->destroy);
        if (!clean || next->snapshot(clean.get(), check.data(), n) != n || bytes != check)
            return "restore";
        env->SetFloatArrayRegion(poses, 0, 68, out);
        if (env->ExceptionCheck()) return "output";
        state.swap(clean); // also exchanges deleters, retiring the old state in its own module
        owner = next;
        __android_log_print(ANDROID_LOG_INFO, "BlackEngine",
            "BEComparison accepted target=%c bytes=%d score=%g x=%g",
            next == &local ? 'A' : 'B', n, out[1], out[4]);
        return nullptr;
    }
};

static void* create() {
    Game game(BEGameCreate(), local.destroy);
    return game ? new (std::nothrow) Session{&local, std::move(game)} : nullptr;
}
static int frame(void* token, int ticks, int buttons, float* poses) {
    auto* s = static_cast<Session*>(token);
    return s ? s->owner->frame(s->state.get(), ticks, buttons, poses) : 0;
}
static int speed(void* token, int value) {
    auto* s = static_cast<Session*>(token);
    return s ? s->owner->speed(s->state.get(), value) : 0;
}
#if BE_PROJECT_SPRITES
static int sprites(void* token, int width, int height, float* data) {
    auto* s = static_cast<Session*>(token);
    return s ? s->owner->sprites(s->state.get(), width, height, data) : -1;
}
#define BEGameSprites be_comparison::sprites
#endif
} // namespace be_comparison

extern "C" JNIEXPORT jint JNICALL
Java_com_blackengine_player_CodePreview_switchGame(JNIEnv* env, jclass, jlong token,
        jint width, jint height, jfloatArray poses) {
    if (!token || width < 1 || width > 65536 || height < 1 || height > 65536 ||
        !poses || env->GetArrayLength(poses) != 68) return -1;
    auto* s = reinterpret_cast<be_comparison::Session*>(token);
    const bool toB = s->owner == &be_comparison::local;
    const char* reason = "exception";
    try {
        reason = s->migrate(toB ? BEComparisonForeign() : &be_comparison::local,
                            env, width, height, poses);
        if (!reason) return toB ? 1 : 0;
    } catch (...) { /* no exception crosses JNI; the original session is still active */ }
    __android_log_print(ANDROID_LOG_WARN, "BlackEngine", "BEComparison rejected target=%c reason=%s",
                        toB ? 'B' : 'A', reason);
    return -1;
}

#define BEGameCreate be_comparison::create
#define BEGameDestroy(token) delete static_cast<be_comparison::Session*>(token)
#define BEGameFrame be_comparison::frame
#define BEGameSpeed be_comparison::speed
#endif
