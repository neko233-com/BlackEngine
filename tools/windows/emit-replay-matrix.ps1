# Private Win32 input driver. Never linked into preview, frame-budget or shipping builds.
param([Parameter(Mandatory)][string]$Unit,[int]$Start,[int]$Count)
$ErrorActionPreference='Stop'
Add-Content -LiteralPath $Unit -Encoding ascii -Value "#define BE_MATRIX_COUNT $Count`n#define BE_MATRIX_START $Start"
Add-Content -LiteralPath $Unit -Encoding ascii -Value @'

struct ReplayMatrix {
    struct Record {
        uint32_t key, phase;
        float poses[20];
        uint32_t hash, coverage;
    };
    static_assert(sizeof(Record)==96);
    unsigned index=0, held=0;
    Record record{};
    void keys(HWND win,unsigned mask) {
        constexpr WPARAM vk[]={'A','D','W','S','Q','E',VK_SPACE,'R'};
        for (unsigned i=0;i<8;++i) {
            unsigned bit=1u<<i;
            if ((mask^held)&bit) SendMessageW(win,(mask&bit)?WM_KEYDOWN:WM_KEYUP,vk[i],0);
        }
        held=mask;
    }
    void replay(HWND win,WindowInput& input,ProjectSession& project) {
        if (!index) SendMessageW(win,WM_SETFOCUS,0,0);
        auto step=[&](unsigned mask,unsigned ticks) {
            keys(win,mask);
            if ((input.buttons()|input.pendingTaps())!=mask) throw std::runtime_error("Matrix input did not reach the window");
            project.frame(win,input,(ticks*1000000000LL+59)/60,false);
        };
        input.resetClock=false;
        project.carry=0;
        step(128,1); // Real R key: reset the Wang session, not the renderer.
        if (project.phase || project.poses[1] || project.poses[4] || project.poses[6])
            throw std::runtime_error("Matrix session did not restart");
        constexpr unsigned direction[]={2,10,8,9,1,5,4,6};
        constexpr unsigned duration[]={1,4,7,8};
        constexpr unsigned mode[]={0,64|16,64|32,64};
        const auto k=unsigned((40503ull*(BE_MATRIX_START+index)+233)%131072);
        for (unsigned g=0;g<3;++g) {
            auto segment=(k>>(g*5))&31;
            step(direction[segment&7]|mode[k>>15],duration[segment>>3]);
        }
        record.key=k;
        record.phase=project.phase;
        std::memcpy(record.poses,project.poses,sizeof(record.poses));
    }
    bool finish(const std::vector<DWORD>& pixels) {
        if (pixels.size()!=320*240) throw std::runtime_error("Matrix readback size mismatch");
        const auto background=pixels.front()&0xffffff;
        uint32_t hash=2166136261u,coverage=0;
        for (auto pixel:pixels) {
            auto rgb=pixel&0xffffff;
            coverage+=rgb!=background;
            hash=(hash^rgb)*16777619u;
        }
        if (!coverage) throw std::runtime_error("Matrix blank GPU output");
        record.hash=hash;
        record.coverage=coverage;
        DWORD bytes=0;
        if (!WriteFile(GetStdHandle(STD_OUTPUT_HANDLE),&record,sizeof(record),&bytes,nullptr) || bytes!=sizeof(record))
            throw std::runtime_error("Matrix output failure");
        return ++index==BE_MATRIX_COUNT;
    }
};
'@
