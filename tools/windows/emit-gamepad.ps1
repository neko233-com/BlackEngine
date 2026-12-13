# Append only to the temporary Windows Wang game translation unit.
param([Parameter(Mandatory)][string]$Unit, [int[]]$GamepadMap)
$ErrorActionPreference='Stop'
$bindings=& "$PSScriptRoot/../gamepad-map.ps1" -Map $GamepadMap
$source=@'

#include <windows.h>
#include <Xinput.h>

// XInput is system-wide, not associated with an HWND. An embedded Player
// may keep simulating while a sibling has focus; never route its pad there.
struct ProjectPad {
    DWORD slot=XUSER_MAX_COUNT;
    unsigned analog{}, down{}, taps{};
    void clear() { slot=XUSER_MAX_COUNT; analog=down=taps=0; }
    unsigned held() const {
#ifdef BE_PROJECT_SPRITES
        return down & 15u; // one choice per press, even across level-ups
#else
        return down & 127u; // only the reset chord is one-shot
#endif
    }
    // Normalize +32767 and -32768 to +/-1. Compare exact rational
    // thresholds without rounding, including -32768 and the 25% endpoint.
    static unsigned axis(int raw,int scale,unsigned previous,unsigned bit) {
        return raw*100 >= scale*35 || ((previous&bit) && raw*100 > scale*25) ? bit : 0;
    }
    void sample(DWORD index,const XINPUT_GAMEPAD& data) {
        if (index!=slot) { clear(); slot=index; }
        // Project constants in be.gamepad/1 slot order. Each analog input
        // needs its own latch even if another control maps to the same bits.
        static constexpr unsigned map[]={@BINDINGS@};
        static_assert(sizeof(map)/sizeof(*map)==18);
        const int x=data.sThumbLX, y=data.sThumbLY, rx=data.sThumbRX, ry=data.sThumbRY;
        analog=axis(-x,32768,analog,1) | axis(x,32767,analog,2)
              |axis(y,32767,analog,4) | axis(-y,32768,analog,8)
              |axis(-rx,32768,analog,16) | axis(rx,32767,analog,32)
              |axis(ry,32767,analog,64) | axis(-ry,32768,analog,128)
              |axis(data.bLeftTrigger,255,analog,256) | axis(data.bRightTrigger,255,analog,512);
        const WORD b=data.wButtons;
        unsigned mask=0;
        if ((b&XINPUT_GAMEPAD_DPAD_LEFT)  || (analog&1)) mask|=map[0];
        if ((b&XINPUT_GAMEPAD_DPAD_RIGHT) || (analog&2)) mask|=map[1];
        if ((b&XINPUT_GAMEPAD_DPAD_UP)    || (analog&4)) mask|=map[2];
        if ((b&XINPUT_GAMEPAD_DPAD_DOWN)  || (analog&8)) mask|=map[3];
        if (b&XINPUT_GAMEPAD_A) mask|=map[4];
        if (b&XINPUT_GAMEPAD_B) mask|=map[5];
        if (b&XINPUT_GAMEPAD_X) mask|=map[6];
        if (b&XINPUT_GAMEPAD_Y) mask|=map[7];
        if (b&XINPUT_GAMEPAD_LEFT_SHOULDER) mask|=map[8];
        if (b&XINPUT_GAMEPAD_RIGHT_SHOULDER) mask|=map[9];
        if (analog&256) mask|=map[10];
        if (analog&512) mask|=map[11];
        if (b&XINPUT_GAMEPAD_LEFT_THUMB)  mask|=map[12];
        if (b&XINPUT_GAMEPAD_RIGHT_THUMB) mask|=map[13];
        if (analog&16)  mask|=map[14];
        if (analog&32)  mask|=map[15];
        if (analog&64)  mask|=map[16];
        if (analog&128) mask|=map[17];
        if ((b&XINPUT_GAMEPAD_START) && (b&XINPUT_GAMEPAD_BACK)) mask|=128;
        taps|=mask & ~down;
        down=mask;
    }
    template<class Read>
    bool poll(bool focused,bool foreground,Read read) {
        if (!focused || !foreground) { clear(); return false; }
        XINPUT_STATE data{};
        if (slot<XUSER_MAX_COUNT) {
            if (read(slot,data)) { sample(slot,data.Gamepad); return true; }
            clear(); // remove pending edges before another pad can take over
        }
        for (DWORD i=0;i<XUSER_MAX_COUNT;++i) {
            if (read(i,data)) { sample(i,data.Gamepad); return true; }
        }
        return false;
    }
};
struct SystemGamepad {
    HMODULE library{};
    decltype(&XInputGetState) get{};
    ULONGLONG retry{};
    SystemGamepad() {
        // Never look for a bundled, PATH or working-directory DLL.
        for (auto dll : {L"xinput1_4.dll",L"xinput9_1_0.dll"}) {
            library=LoadLibraryExW(dll,nullptr,LOAD_LIBRARY_SEARCH_SYSTEM32);
            if (!library) continue;
            get=reinterpret_cast<decltype(get)>(GetProcAddress(library,"XInputGetState"));
            if (get) return;
            FreeLibrary(library); library=nullptr;
        }
        std::cerr<<"System XInput unavailable; no gamepad input\n";
    }
    ~SystemGamepad() { if (library) FreeLibrary(library); }
    void update(ProjectPad& pad,HWND win,bool focused) {
        if (!get) { pad.clear(); return; }
        const bool target=focused && GetFocus()==win;
        const bool foreground=target && GetForegroundWindow()==GetAncestor(win,GA_ROOT);
        const auto now=GetTickCount64();
        if (now<retry) return;
        // Searching absent slots can be slow. Re-scan once per second;
        // an active controller is always sampled before the frame step.
        if (!pad.poll(target,foreground,[this](DWORD i,XINPUT_STATE& data){ return get(i,&data)==ERROR_SUCCESS; }) && foreground)
            retry=now+1000;
    }
};
'@
Add-Content -LiteralPath $Unit -Encoding utf8NoBOM -Value $source.Replace('@BINDINGS@',($bindings -join ','))
