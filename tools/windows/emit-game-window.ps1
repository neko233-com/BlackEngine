# Win32 clock, persistent project instance and title bar. Simulation,
# transforms, pickups and camera are entirely supplied by the Wang project.
param([Parameter(Mandatory)][string]$Unit,[ValidateSet('', 'player-position')][string]$Hud='')
$ErrorActionPreference='Stop'
if ($Hud -eq 'player-position') {
    Add-Content -LiteralPath $Unit -Encoding ascii -Value '#define BE_PLAYER_POSITION_HUD 1'
}
Add-Content -LiteralPath $Unit -Encoding utf8NoBOM -Value @'

#include <algorithm>
static void previewProfile() {
    // A project shortcut has its own cache, even with two simultaneous
    // projects. Change only the preview process's environment.
    wchar_t path[32768];
    DWORD n=GetModuleFileNameW(nullptr,path,32768);
    if (!n || n>=32768) throw std::runtime_error("Unknown preview directory");
    auto slash=wcsrchr(path,L'\\');
    if (!slash) throw std::runtime_error("Invalid preview directory");
    *slash=0;
    if (!SetEnvironmentVariableW(L"LOCALAPPDATA",path)) throw std::runtime_error("Preview profile unavailable");
}
#ifndef BE_HOT_SCHEMA
// A normal player has no loader. These calls bind directly at compile time.
struct ProjectCode {
    void* game = BEGameCreate();
    static constexpr auto frame = &BEGameFrame;
    static constexpr auto speed = &BEGameSpeed;
#ifdef BE_PROFILE_IDS
    static constexpr auto profileSnapshot = &BEGameSnapshot;
#endif
#ifdef BE_PROJECT_SPRITES
    static constexpr auto sprites = &BEGameSprites;
#endif
    ~ProjectCode() { BEGameDestroy(game); }
};
#endif
struct ProjectSession {
    ProjectCode code;
    const wchar_t* playerTag=L"";
    int64_t carry{};
    int phase{};
    float poses[68]{};
#ifdef BE_PARTICLES
    std::unique_ptr<BePlayerParticles> particles=std::make_unique<BePlayerParticles>();
#ifdef BE_PROJECT_SPRITES
    bool hasSpritePose=false;
#endif
#endif
#ifdef BE_PROJECT_SPRITES
    float instances[8192]{};
#endif
    float score=-1, targets=-1;
#ifdef BE_PLAYER_POSITION_HUD
    bool gameplayPaused=false;
    std::wstring lastCaption;
    void setPaused(HWND win,WindowInput& input,bool value) {
        if (gameplayPaused==value) return;
        gameplayPaused=value;
        carry=0;
        input.clearTaps();
        input.resetClock=true;
        step(0,128);
        step(0,0); // Re-arm the project's edge detector for the next transition.
        reflect(win,input,false,0,0);
    }
#endif
    ProjectSession() {
        if (!code.game) throw std::runtime_error("Wang project startup failed");
    }
    ProjectSession(const ProjectSession&)=delete;
    int selectedSpeed=0;
    int selectedQualityTier=0;
    uint32_t selectedQualityMask=0;
    int32_t selectedQuality[14]{};
    bool speed(int n) {
        if (!code.speed(code.game,n)) return false;
        selectedSpeed=n;
        return true;
    }

    bool installSettings(int n,const int32_t* settings,int qualityTier=-1,
                         uint32_t qualityMask=0,const int32_t* quality=nullptr) {
        if (qualityTier<0 && (qualityMask || quality)) return false;
        if (qualityTier>=0 && (!quality || qualityTier>3 || (qualityMask & ~0x3fffu))) return false;
        if (qualityTier>=0) {
            selectedQualityTier=qualityTier;
            selectedQualityMask=qualityMask;
            std::memcpy(selectedQuality,quality,sizeof(selectedQuality));
        } else {
            selectedQualityTier=0;
            selectedQualityMask=0;
            std::memset(selectedQuality,0,sizeof(selectedQuality));
        }
#ifdef BE_PARTICLES
        std::unique_ptr<BePlayerParticles> candidate;
        try {
            if (!particles->matches(settings)) candidate=std::make_unique<BePlayerParticles>(settings);
        } catch (...) { return false; }
        if (!speed(n)) return false;
        if (candidate) particles.swap(candidate);
        return true;
#else
        return (!settings || !settings[0]) && speed(n);
#endif
    }

    void step(int ticks,unsigned buttons,bool manualStep=false) {
#if defined(BE_PARTICLES) && defined(BE_PROJECT_SPRITES)
        // A restored Session can already be thousands of ticks into play,
        // whereas the presentation-only emitter always starts fresh. Usually
        // a redraw publishes the initial pose. Prime it if a step comes first.
        if (!hasSpritePose && ticks && !code.frame(code.game,0,0,poses))
            throw std::runtime_error("Missing initial sprite pose");
        const double previousTick=poses[0];
#endif
        if (!code.frame(code.game,ticks,buttons,poses))
            throw std::runtime_error("Wang project frame failed");
        for (float value : poses) if (!std::isfinite(value))
            throw std::runtime_error("Invalid Wang project transform");
        // Material spin uses the exact simulation clock: one degree per
        // consumed tick. Queries, lost focus and cache polls consume none.
        if (ticks) phase=(buttons & 128) ? 0 : (phase+ticks)%360;
#ifdef BE_PARTICLES
#ifdef BE_PROJECT_SPRITES
        // A sprite frame can hit upgrade/death partway through a batch.
        // The published frame counter already includes gameplay speed.
        hasSpritePose=true;
        if (ticks && (buttons&128)) particles->advance(1,128,1);
        else if (ticks) {
            const double consumed=double(poses[0])-previousTick;
            if (!std::isfinite(consumed) || consumed<0 || consumed>32 || consumed!=std::floor(consumed))
                throw std::runtime_error("Invalid sprite particle clock");
            particles->advance(int(consumed),0,1);
        }
#else
        particles->advance(ticks,buttons,manualStep ? 1 : selectedSpeed);
#endif
#endif
    }
    int frame(HWND win,WindowInput& input,int64_t elapsed,bool trace) {
        // Accumulate at 60 Hz. Suspend drops held keys, queued taps and
        // pending time, so focus changes cannot cause catch-up movement.
        bool focused=input.audio.focused;
#ifdef BE_PROFILE_IDS
        focused=focused || input.editor;
        const bool manual=input.steps!=0;
        if (input.paused || manual) { carry=0; elapsed=0; }
#endif
        if (!focused || input.resetClock) { carry=0; elapsed=0; }
        int64_t ns=(std::clamp)(elapsed,int64_t(0),int64_t(1000000000));
        int64_t scaled=carry+ns*60;
        carry=scaled%1000000000;
        int ticks=(std::min)(8,int(scaled/1000000000));
        unsigned held=input.buttons() | input.pad.held();
        unsigned buttons=held | input.pendingTaps();
#ifdef BE_PLAYER_POSITION_HUD
        if (gameplayPaused) {
            carry=0;
            step(0,0);
            reflect(win,input,trace,0,0);
            return 0;
        }
        held &= ~128u;
        buttons &= ~128u;
#endif
#ifdef BE_PROFILE_IDS
        if (manual) {
            // A project can scale ticks internally. Temporarily request 1x;
            // zero restores the compiled speed, otherwise restore BE4's value.
            if (!code.speed(code.game,1)) throw std::runtime_error("Cannot step project");
            step(1,buttons,true);
            if (!code.speed(code.game,selectedSpeed)) throw std::runtime_error("Cannot restore project speed");
            --input.steps;
            ticks=1;
        } else
#endif
        if (ticks && buttons!=held) {
            // A tap released before the first step belongs to one tick,
            // not the entire batch when the renderer is behind.
            step(1,buttons);
            if (ticks>1) step(ticks-1,held);
        } else step(ticks,ticks ? held : 0);
        if (ticks) input.clearTaps();
        reflect(win,input,trace,ticks,buttons);
        return ticks; // Host steps actually sent, before any game-specific time scaling.
    }
    void reflect(HWND win,WindowInput& input,bool trace,int ticks,unsigned buttons) {
#ifdef BE_PROJECT_SPRITES
        input.status=poses[2]==1 ? 1 : poses[2]==2 ? 2 : 0;
        if (input.dragging && (input.status || (buttons&128))) input.endDrag(win);
        if (score<0) {
            score=0;
            wchar_t caption[180];
            const auto controls=ProjectKeyboard::custom ? L"Custom keys" : L"WASD / arrows   1 2 3: upgrade";
            if (input.status==0) swprintf_s(caption,L"%ls%ls",playerTag,projectTitle);
            else swprintf_s(caption,L"%ls%ls   |   %ls   R: restart",playerTag,projectTitle,controls);
            if (!SetWindowTextW(win,caption)) throw std::runtime_error("Window title update failed");
        }
        if (trace) std::cerr<<"GAME ticks="<<ticks<<" buttons="<<(ticks ? buttons : 0)
            <<" tick="<<poses[0]<<" score="<<poses[1]<<" status="<<poses[2]<<" level="<<poses[3]
            <<" x="<<poses[4]<<" hp="<<poses[5]<<" y="<<poses[6]<<" maxHP="<<poses[7]
            <<" kills="<<poses[8]<<" xp="<<poses[9]<<" threshold="<<poses[10]<<" enemies="<<poses[11]
            <<" bullets="<<poses[12]<<" gems="<<poses[13]<<" shield="<<poses[14]<<" choices="<<poses[15]
            <<" first="<<poses[16]<<" second="<<poses[17]<<" third="<<poses[18]<<"\n";
#else
#ifdef BE_PLAYER_POSITION_HUD
        const LANGID language=GetUserDefaultUILanguage();
        const bool traditional=PRIMARYLANGID(language)==LANG_CHINESE &&
            (SUBLANGID(language)==SUBLANG_CHINESE_TRADITIONAL || SUBLANGID(language)==SUBLANG_CHINESE_HONGKONG ||
             SUBLANGID(language)==SUBLANG_CHINESE_MACAU);
        const bool chinese=PRIMARYLANGID(language)==LANG_CHINESE;
        const wchar_t* status=gameplayPaused
            ? (traditional ? L"已暫停 · 按 Enter 或 Esc 繼續" : chinese ? L"已暂停 · 按 Enter 或 Esc 继续" : L"Paused · press Enter or Esc to resume")
            : (traditional ? L"WASD 移動　Q/E 環繞　Space 拾取　Esc 暫停" : chinese ? L"WASD 移动　Q/E 环绕　Space 拾取　Esc 暂停" : L"WASD move   Q/E orbit   Space pick up   Esc pause");
        wchar_t caption[256];
        swprintf_s(caption,L"%ls%ls   |   X %.2f  Y %.2f  Z %.2f   |   %ls",playerTag,projectTitle,
                   double(poses[1]),double(poses[2]),double(poses[3]),status);
        if (lastCaption!=caption) {
            if (!SetWindowTextW(win,caption)) throw std::runtime_error("Window title update failed");
            lastCaption=caption;
        }
#else
        if (score!=poses[1] || targets!=poses[3]) {
            score=poses[1]; targets=poses[3];
            wchar_t caption[208];
            const auto controls=ProjectKeyboard::custom ? L"Custom keys" : L"WASD / arrows   Q E   Space: pick up";
            swprintf_s(caption,L"%ls%ls   |   %.0f / %.0f   |   %ls   R: restart",playerTag,projectTitle,score,targets,controls);
            if (!SetWindowTextW(win,caption)) throw std::runtime_error("Window title update failed");
        }
#endif
        if (trace) std::cerr<<"GAME ticks="<<ticks<<" buttons="<<(ticks ? buttons : 0)<<" phase="<<phase
            <<" yaw="<<poses[0]<<" score="<<poses[1]<<" flash="<<poses[2]<<" total="<<poses[3]
            <<" x="<<poses[4]<<" z="<<poses[6]<<" targetX="<<poses[8]<<" targetYaw="<<poses[11]<<"\n";
#endif
    }
};
'@
