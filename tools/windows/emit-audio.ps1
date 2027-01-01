# Native Win32 ABI, appended to the temporary Wang AOT translation unit.
param([Parameter(Mandatory)][string]$Unit)
$ErrorActionPreference = 'Stop'
Add-Content -LiteralPath $Unit -Encoding utf8NoBOM -Value (Get-Content -Raw -LiteralPath "$PSScriptRoot/adaptive-display.h")
Add-Content -LiteralPath $Unit -Encoding utf8NoBOM -Value @'

#include <windows.h>
#include <bcrypt.h>
#include <xaudio2.h>
#include <algorithm>
#include <atomic>
#include <chrono>
#include <memory>
#pragma comment(lib, "xaudio2.lib")
#pragma comment(lib, "ole32.lib")

// Shared immutable PCM is retained by the source voice, not by XAudio2.
// No conversion or parsing in the audio thread.
struct AudioBank {
    struct Clip {
        DWORD cue, frames;
        std::shared_ptr<const std::vector<BYTE>> pcm;
    };
    std::vector<Clip> clips;
    std::string fingerprint;
    using Ptr = std::shared_ptr<const AudioBank>;

    static DWORD u32(const BYTE* p) {
        DWORD v;
        std::memcpy(&v,p,sizeof(v));
        return v;
    }
    static std::string digest(const BYTE* bytes,DWORD size) {
        BYTE hash[32];
        if (BCryptHash(BCRYPT_SHA256_ALG_HANDLE,nullptr,0,const_cast<BYTE*>(bytes),size,hash,32)<0) return "error";
        std::string text;
        for (auto b : hash) {
            text += "0123456789ABCDEF"[b>>4];
            text += "0123456789ABCDEF"[b&15];
        }
        return text;
    }
    static Ptr decode(const BYTE* bytes,DWORD size,bool probe) {
        if (size<24 || size>6291456 || size%4 || std::memcmp(bytes,"BAK1",4) || u32(bytes+4)!=48000) return {};
        DWORD count=u32(bytes+8), offset=12, prev=0;
        if (!count || count>64) return {};
        auto bank = std::make_shared<AudioBank>();
        for (DWORD i=0; i<count; ++i) {
            if (size-offset<8) return {};
            DWORD cue = u32(bytes+offset), frames = u32(bytes+offset+4);
            offset += 8;
            if ((!i && cue!=1) || cue<=prev || cue>65535 || !frames || frames>480000 || frames>(size-offset)/4) return {};
            bank->clips.push_back({cue,frames,std::make_shared<std::vector<BYTE>>(bytes+offset,bytes+offset+frames*4)});
            prev=cue;
            offset += frames*4;
        }
        if (size!=offset) return {};
        if (probe) bank->fingerprint=digest(bytes,size);
        return bank;
    }
};

struct PlayerAudio final : IXAudio2EngineCallback {
    struct Voice {
        IXAudio2SourceVoice* source = nullptr;
        AudioBank::Clip clip{};
        void release() {
            // DestroyVoice waits for pending audio-thread accesses to pAudioData.
            source->DestroyVoice();
            source = nullptr;
            clip = {};
        }
    } voices[8];
    IXAudio2* engine = nullptr;
    IXAudio2MasteringVoice* master = nullptr;
    std::atomic<HRESULT> deviceError{S_OK};
    bool com=false, focused=false, muted=false;
    const bool probe;
    AudioBank::Ptr base, independent, current;
    explicit PlayerAudio(bool verify) : probe(verify) {
#ifdef BE_HAS_BASE_AUDIO
        HRSRC id=FindResourceW(nullptr,MAKEINTRESOURCEW(302),MAKEINTRESOURCEW(10));
        HGLOBAL bank=id ? LoadResource(nullptr,id) : nullptr;
        auto p=bank ? static_cast<const BYTE*>(LockResource(bank)) : nullptr;
        if (!p || !(base=AudioBank::decode(p,SizeofResource(nullptr,id),probe)))
            throw std::runtime_error("Invalid bundled BAK1 resource");
#endif
        independent=base;
        selectBank(base);
    }
    ~PlayerAudio() { shutdown(); if (com) CoUninitialize(); }
    void STDMETHODCALLTYPE OnProcessingPassStart() override {}
    void STDMETHODCALLTYPE OnProcessingPassEnd() override {}
    void STDMETHODCALLTYPE OnCriticalError(HRESULT hr) override { deviceError.store(hr); }
    void selectBank(const AudioBank::Ptr& bank) {
        current=bank;
        if (probe) std::cerr<<"BE5 bank="<<(current ? current->fingerprint : "none")<<"\n";
    }
    bool replace(HANDLE f,DWORD size) {
        auto next=base;
        if (f) {
            if (size<24 || size>6291456) return false;
            std::vector<BYTE> bytes(size);
            DWORD n;
            if (!ReadFile(f,bytes.data(),size,&n,nullptr) || n!=size ||
                !(next=AudioBank::decode(bytes.data(),size,probe))) return false;
        }
        independent=next;
        selectBank(next);
        return true;
    }
    unsigned shutdown() {
        unsigned stopped=0;
        for (auto& v:voices) if (v.source) { v.release(); ++stopped; }
        if (master) { master->DestroyVoice(); master=nullptr; }
        if (engine) { engine->UnregisterForCallbacks(this); engine->Release(); engine=nullptr; }
        return stopped;
    }
    void suspend() {
        focused=false;
        auto stopped=shutdown();
        if (probe && stopped) std::cerr<<"BE5 suspend stopped="<<stopped<<"\n";
    }
    bool ok(HRESULT hr) {
        if (SUCCEEDED(hr)) return true;
        char error[96];
        std::snprintf(error,sizeof(error),"BE5 XAudio2 failed HRESULT=0x%08lX\n",(unsigned long)hr);
        OutputDebugStringA(error);
        if (probe) std::cerr<<error;
        shutdown();
        return false;
    }
    // Local output bus only. Existing voices advance silently; never touch
    // endpoint or session volume and never recreate a voice just to mute.
    bool setMuted(bool value) {
        if (master && !ok(master->SetVolume(value ? 0.f : 1.f))) return false;
        muted=value;
        return true;
    }
    bool open() {
        if (master) return true;
        if (!com) {
            if (!ok(CoInitializeEx(nullptr,COINIT_MULTITHREADED))) return false;
            com=true;
        }
        if (!ok(XAudio2Create(&engine,0,XAUDIO2_DEFAULT_PROCESSOR)) || !ok(engine->RegisterForCallbacks(this)) ||
            !ok(engine->CreateMasteringVoice(&master))) return false;
        // Focus loss and device errors can tear down the entire audio graph.
        if (muted && !setMuted(true)) return false;
        if (probe) {
            XAUDIO2_VOICE_DETAILS details{};
            master->GetVoiceDetails(&details);
            std::cerr<<"BE5 XAudio2 master channels="<<details.InputChannels<<" rate="<<details.InputSampleRate<<"\n";
        }
        return true;
    }
    unsigned reap(bool inspect=false) {
        if (!ok(deviceError.exchange(S_OK))) return 0;
        unsigned active=0;
        for (auto& v:voices) if (v.source) {
            XAUDIO2_VOICE_STATE state{};
            v.source->GetState(&state);
            if (state.BuffersQueued) ++active;
            if (probe && (inspect || !state.BuffersQueued)) {
                std::cerr<<"BE5 "<<(state.BuffersQueued ? "live" : "done")<<" cue="<<v.clip.cue
                    <<" samples="<<state.SamplesPlayed<<" pcm="
                    <<AudioBank::digest(v.clip.pcm->data(),v.clip.frames*4)<<"\n";
            }
            if (!state.BuffersQueued) v.release();
        }
        return active;
    }
    void play(DWORD cue) {
        if (!focused) return;
        const AudioBank::Clip* clip=nullptr;
        if (current) for (auto& c:current->clips) if (c.cue==cue) { clip=&c; break; }
        if (!clip) {
            if (probe) std::cerr<<"BE5 missing cue="<<cue<<"\n";
            return;
        }
        if (reap(probe)>=8 || !open()) return; // Drop the new trigger, never cut a playing voice.
        for (auto& v:voices) if (!v.source) {
            WAVEFORMATEX fmt{WAVE_FORMAT_PCM,2,48000,192000,4,16,0};
            if (!ok(engine->CreateSourceVoice(&v.source,&fmt))) return;
            v.clip=*clip;
            XAUDIO2_BUFFER buffer{};
            buffer.Flags=XAUDIO2_END_OF_STREAM;
            buffer.AudioBytes=clip->frames*4;
            buffer.pAudioData=clip->pcm->data();
            // No system/session gain changes. Verification always sets and checks
            // zero gain on this source before the device sees the first buffer.
            if (!ok(v.source->SetVolume(probe ? 0.f : 1.f))) return;
            float gain;
            v.source->GetVolume(&gain);
            if (probe && gain!=0.f) { ok(E_FAIL); return; }
            if (!ok(v.source->SubmitSourceBuffer(&buffer)) || !ok(v.source->Start())) return;
            if (probe) {
                std::cerr<<"BE5 play cue="<<cue<<" gain="<<gain<<" frames="<<clip->frames
                    <<" pcm="<<AudioBank::digest(buffer.pAudioData,buffer.AudioBytes)<<"\n";
            }
            return;
        }
    }
};

#ifdef BE_PROFILE_IDS
// Written and queried on the window thread. The live player is paced at
// 60 Hz; keep over two seconds of slots without per-frame allocations.
struct PlayerPresents {
    using Clock=std::chrono::steady_clock;
    static constexpr unsigned capacity=128;
    Clock::time_point stamps[capacity]{};
    uint64_t total=0;
    unsigned recent=0;
    void record() {
        stamps[total%capacity]=Clock::now();
        ++total;
        if (recent<capacity) ++recent;
    }
    unsigned lastSecond() {
        const auto cutoff=Clock::now()-std::chrono::seconds(1);
        while (recent && stamps[(total-recent)%capacity]<=cutoff) --recent;
        return recent;
    }
};
#endif

struct WindowInput {
    PlayerAudio& audio;
#if defined(BE_PROJECT_GAME) && defined(BE_ADAPTIVE_DISPLAY) && !defined(BE_EDITOR_PLAY)
    BeAdaptiveDisplay display;
#endif
#ifdef BE_PLAYER_HUD
    std::vector<RECT> hudHits;
    int64_t hudClick=0;
#endif
    bool resetClock=true;
    BYTE events[256]{};
    int count{};
#ifdef BE_PROJECT_GAME
    unsigned taps{};
    ProjectKeyboard keyboard;
    ProjectPad pad;
    unsigned pendingTaps() const { return keyboard.taps | taps | pad.taps; }
    void clearTaps() { keyboard.taps=taps=pad.taps=0; }
#ifdef BE_PROFILE_IDS
    PlayerPresents presents;
    bool keyboardBlocked=false, keyboardCue[256]{};
    void blockKeyboard(bool blocked) {
        keyboardBlocked=blocked;
        if (!blocked) return;
        keyboard.clear();
        // Action keys can also queue behavior events shared with mouse buttons.
        // Keep non-keyboard events in their original order.
        int kept=0;
        for (int i=0;i<count;++i) if (!keyboardCue[i]) {
            events[kept]=events[i];
            keyboardCue[kept++]=false;
        }
        count=kept;
    }
    bool editorSlot=false, paused=false, closeAfterSteps=false, linked=false;
    // The linked gate only controls P1's next submission. It must never
    // consume the independent player's local clock or queued steps.
    bool linkHost=false, linkPause=false, linkStep=false;
    int heldTick=-1;
    uint32_t heldPose=0;
    int32_t heldVfx=-1; // No particle emitter in this build.
    HWND editor=nullptr, controlsParent=nullptr;
    uint64_t steps=0;
    LONG64 inspectFrame=0,inspectResult=0;
    int inspectPass=0;
    void endInspection(LONG64 result=0) {
        inspectFrame=inspectPass=0;
        inspectResult=result;
        clearTaps(); count=0; resetClock=true;
    }
    LRESULT inspect(HWND win,WPARAM pass,LPARAM frame) {
        auto parent=dock(win);
        if (!parent || editor!=parent || controlsParent!=parent || linked) return 0;
        if (pass==5 && !frame) return LRESULT(inspectResult);
        if (!pass && !frame) { endInspection(); return 1; }
        if (pass<1 || (pass>4 && pass!=6) || frame<1 || frame>9007199254740991LL || steps || closeAfterSteps) return 0;
        endInspection();
        inspectPass=int(pass);
        inspectFrame=frame;
        return 1;
    }
    HWND dock(HWND win) const {
        if (!editorSlot || !(GetWindowLongPtrW(win,GWL_STYLE)&WS_CHILD)) return nullptr;
        HWND parent=GetParent(win);
        wchar_t name[64]{};
        if (!parent || !GetClassNameW(parent,name,64) || wcscmp(name,L"WangGpuDesktop")) return nullptr;
        return parent;
    }
    int64_t editorRate=100, rateCarry=0;
    LRESULT timeScale(HWND win, LPARAM rate) {
        auto parent=dock(win);
        if (!parent || parent!=editor || controlsParent!=parent || linked || rate<0 || rate>200) return 0;
        editorRate=rate;
        return 1;
    }
    int64_t scaledElapsed(int64_t elapsed) {
        if (resetClock || paused || steps) { rateCarry=0; return 0; }
        if (editorRate==100 && !rateCarry) return elapsed;
        const int64_t total=(std::clamp)(elapsed,int64_t(0),int64_t(1000000000))*editorRate+rateCarry;
        rateCarry=total%100;
        return total/100;
    }
    LRESULT transport(HWND win, WPARAM command) {
        auto parent=dock(win);
        if (!parent || command>16) return 0;
        // Per-seat controls work on the linked observer too. They must not
        // enter the transport barrier or implicitly bind a new parent.
        if (command>=10) {
            if (editor!=parent || controlsParent!=parent) return 0;
            if (command<=11) { blockKeyboard(command==10); return 1; }
            if (command<=13) return audio.setMuted(command==12) ? 1 : 0;
            if (command==14) return 1 | (keyboardBlocked ? 2 : 0) | (audio.muted ? 4 : 0);
            if (command==15) return LRESULT(presents.lastSecond())+1;
            return LRESULT(presents.total)+1;
        }
        if (linked && command!=3) {
            if (command==4) return LRESULT(heldTick)+2;
            // Widen before adding the result tag: 0xffffffff is a valid
            // FNV hash. A zero result means no confirmed measurement.
            if (command==8) return heldTick<0 ? 0 : LRESULT(heldPose)+1;
            if (command==9) return heldTick<0 ? 0 : LRESULT(heldVfx)+2;
            if (!linkHost || command<5) return 0;
            if (command==6) {
                if (heldTick<0 || !linkPause || linkStep) return 0;
                linkStep=true;
            }
            if (command==7) {
                if (linkStep) return 0;
                linkPause=false;
            }
            if (command==5) linkPause=true;
            else heldTick=-1;
            clearTaps(); count=0;
            return 1;
        }
        if (command>3) return 0;
        editor=parent;
        if (command==3) { controlsParent=parent; return 1; }
        if (inspectPass) return 0;
        if (command==2) ++steps;
        if (paused != (command!=0)) {
            paused=command!=0;
            // Never carry a released tap across a pause boundary.
            clearTaps(); count=0;
            resetClock=true;
        }
        return 1;
    }
    bool shortcut(HWND win, LPARAM flags) const {
        auto parent=dock(win);
        if (!parent || GetFocus()!=win || !(GetKeyState(VK_CONTROL)&0x8000)) return false;
        bool shift=(GetKeyState(VK_SHIFT)&0x8000)!=0;
        bool alt=(GetKeyState(VK_MENU)&0x8000)!=0;
        if (shift && alt) return false;
        if (!(flags & (1L<<30)))
            PostMessageW(parent,WM_APP+32,alt ? 2 : shift ? 1 : 0,reinterpret_cast<LPARAM>(win));
        return true;
    }
#endif
#ifdef BE_PROJECT_SPRITES
    // Primary touch is promoted to mouse messages by Win32. Keep a drag
    // independent of keyboard events, including loss of capture or focus.
    // status 0 projects receive a compact pointer click protocol on bits 8 (strobe) and 4 (data):
    // eight consecutive frames carry 4-bit x bin then 4-bit y bin of the 1920x1080 design space.
    unsigned drag{};
    POINT origin{};
    int lastX=0,lastY=0;
    bool dragging=false;
    bool clickMoved=false;
    int status{};
    unsigned clickBits=0;
    int clickLeft=0;
    unsigned buttons() {
        if (clickLeft>0) {
            unsigned bit=(clickBits >> (clickLeft-1)) & 1u;
            --clickLeft;
            return 8u | (bit ? 4u : 0u);
        }
        return keyboard.held() | drag;
    }
    void endDrag(HWND win,bool click=false) {
        if (click && dragging && !clickMoved && audio.focused && clickLeft==0) {
            RECT r;
            if (GetClientRect(win,&r) && r.right>0 && r.bottom>0) {
                int nx=lastX*16/r.right; if (nx<0) nx=0; if (nx>15) nx=15;
                int ny=lastY*32/r.bottom; if (ny<0) ny=0; if (ny>31) ny=31;
                clickBits=(unsigned)(nx*32+ny);
                clickLeft=9;
            }
        }
        dragging=false;
        drag=0;
        clickMoved=false;
        if (GetCapture()==win) ReleaseCapture();
    }
    void beginDrag(HWND win,int x,int y) {
        RECT r;
        if (!audio.focused || !GetClientRect(win,&r) || r.right<1 || r.bottom<1) return;
        int unit=(std::min)(r.right,r.bottom);
        if (status==2 || ((r.right-x)*90<=12*unit && y*90<=12*unit)) taps|=128;
        else if (status==1) {
            taps|=x<r.right/3 ? 16 : x<2*r.right/3 ? 32 : 64;
            trigger(1);
        } else {
            origin={x,y};
            lastX=x; lastY=y;
            dragging=true;
            clickMoved=false;
            drag=0;
            if (IsWindowVisible(win)) SetCapture(win);
        }
    }
    void moveDrag(int x,int y) {
        if (!dragging) return;
        lastX=x; lastY=y;
        int dx=x-origin.x,dy=y-origin.y;
        if (abs(dx)>10 || abs(dy)>10) clickMoved=true;
        drag=0;
        if (abs(dx)>10 && abs(dx)*2>=abs(dy)) drag|=dx<0 ? 1 : 2;
        if (abs(dy)>10 && abs(dy)*2>=abs(dx)) drag|=dy<0 ? 4 : 8;
        taps|=drag;
    }
#else
    unsigned buttons() const { return keyboard.held(); }
#endif
#endif
    void trigger(BYTE cue,bool keyboard=false) {
#ifdef BE_PROFILE_IDS
        if (paused || heldTick>=0 || linkPause) return;
#endif
        if (!audio.focused) return;
        if (count<256) {
#ifdef BE_PROFILE_IDS
            keyboardCue[count]=keyboard;
#endif
            events[count++]=cue;
        }
        audio.play(cue);
    }
    void suspend() {
        resetClock=true;
        count=0;
#ifdef BE_PROJECT_GAME
        keyboard.clear(); clearTaps();
        pad.clear();
#endif
        audio.suspend();
    }
};
static LRESULT CALLBACK playerWindow(HWND win,UINT msg,WPARAM key,LPARAM data) {
    auto input=reinterpret_cast<WindowInput*>(GetWindowLongPtrW(win,GWLP_USERDATA));
#if defined(BE_PROJECT_GAME) && defined(BE_ADAPTIVE_DISPLAY) && !defined(BE_EDITOR_PLAY)
    if (input && !input->audio.probe && input->display.handle(win,msg,key,data)) return 0;
#endif
#ifdef BE_PROFILE_IDS
    if (input) {
        if (msg==WM_APP+33) return input->inspect(win,key,data);
        if (msg==WM_APP+31 && key==18) return input->timeScale(win,data);
        if (msg==WM_APP+31) return data==0 ? input->transport(win,key) : 0;
        if ((msg==WM_KEYDOWN || msg==WM_SYSKEYDOWN) && key=='P' && input->shortcut(win,data)) return 0;
        if (msg==WM_CLOSE && input->steps) { input->closeAfterSteps=true; return 0; }
    }
#endif
#ifdef BE_PROJECT_GAME
    if (input && msg==WM_LBUTTONDOWN && GetParent(win)) SetFocus(win);
#endif
#ifdef BE_PLAYER_HUD
    if(input && msg==WM_LBUTTONDOWN){
        POINT p{short(LOWORD(data)),short(HIWORD(data))};
        for(const auto& hit:input->hudHits) if(PtInRect(&hit,p)){
            input->hudClick=(int64_t(p.x)+1)*16384+p.y+1;
            return 0;
        }
    }
#endif
#ifdef BE_PROJECT_SPRITES
    if (input && (msg==WM_KILLFOCUS || msg==WM_DESTROY || msg==WM_CANCELMODE || msg==WM_CAPTURECHANGED ||
        (msg==WM_SHOWWINDOW && !key) || (msg==WM_SIZE && key==SIZE_MINIMIZED) ||
        (msg==WM_POWERBROADCAST && key==PBT_APMSUSPEND))) input->endDrag(win);
#endif
    if (input) switch (msg) {
        case WM_SETFOCUS: input->audio.focused=true; input->resetClock=true; break;
        case WM_KILLFOCUS: case WM_DESTROY: input->suspend(); break;
        case WM_SIZE: if (key==SIZE_MINIMIZED) input->suspend(); break;
        case WM_SHOWWINDOW: if (!key) input->suspend(); break;
        case WM_POWERBROADCAST:
            if (key==PBT_APMSUSPEND) input->suspend();
            if (key==PBT_APMRESUMEAUTOMATIC) {
                input->audio.focused=GetFocus()==win;
                input->resetClock=true;
            }
            break;
#ifdef BE_PROJECT_GAME
        case WM_KEYUP: case WM_SYSKEYUP: input->keyboard.update(key,false); break;
#endif
        case WM_KEYDOWN:
            if (data&(1L<<30)) break;
#ifdef BE_PROFILE_IDS
            // Editor shortcut routing above stays live, as do mouse and pad.
            if (input->keyboardBlocked) return 0;
#endif
#ifdef BE_PROJECT_GAME
            if (input->audio.focused) {
                const auto cue=input->keyboard.update(key,true);
                if (cue) input->trigger(cue,true);
            }
#else
            if (key==VK_SPACE) input->trigger(1,true);
            if (key=='2' || key==VK_NUMPAD2) input->trigger(2,true);
#endif
            break;
#ifdef BE_PROJECT_SPRITES
        case WM_LBUTTONDOWN: input->beginDrag(win,short(LOWORD(data)),short(HIWORD(data))); return 0;
        case WM_MOUSEMOVE: input->moveDrag(short(LOWORD(data)),short(HIWORD(data))); break;
        case WM_LBUTTONUP: input->endDrag(win,true); return 0;
#else
        case WM_LBUTTONDOWN: input->trigger(1); break;
#endif
        case WM_RBUTTONDOWN: input->trigger(2); break;
    }
    return DefWindowProcW(win,msg,key,data);
}
'@
