# Compiled only into the isolated, hidden Windows frame-budget test.
param([Parameter(Mandatory)][string]$Unit,[Parameter(Mandatory)][int]$Frames)
$ErrorActionPreference='Stop'
Add-Content -LiteralPath $Unit -Encoding ascii -Value "#define BE_FRAME_COUNT $Frames"
Add-Content -LiteralPath $Unit -Encoding ascii -Value @'
#include <psapi.h>
#ifndef BE_D3D12
#include <GL/gl.h>
#endif
#include <chrono>
#pragma comment(lib, "psapi.lib")
struct FrameBudget {
    using Clock=std::chrono::steady_clock;
    using Time=Clock::time_point;
    static constexpr int warm=120, frames=BE_FRAME_COUNT, total=warm+frames+2;
    std::vector<int64_t> samples=std::vector<int64_t>(frames);
    BCRYPT_HASH_HANDLE stream{};
    int index=-warm, moves=0, resets=0, maxBatch=0;
    int64_t cpu=0, spriteCpu=0, duration=0;
    SIZE_T memory[3]{};
    Time start, current;
    float x{},y{};
    WPARAM held=0;
    static SIZE_T privateBytes() {
        PROCESS_MEMORY_COUNTERS_EX stats{};
        if (!GetProcessMemoryInfo(GetCurrentProcess(),reinterpret_cast<PROCESS_MEMORY_COUNTERS*>(&stats),sizeof(stats))
            || !stats.PrivateUsage) throw std::runtime_error("Process private bytes unavailable");
        return stats.PrivateUsage;
    }
    static int64_t ns(Time a,Time b) {
        return std::chrono::duration_cast<std::chrono::nanoseconds>(a-b).count();
    }
    FrameBudget(HWND win) {
        if (BCryptCreateHash(BCRYPT_SHA256_ALG_HANDLE,&stream,nullptr,0,nullptr,0,0)<0)
            throw std::runtime_error("No SHA-256 stream");
#ifdef BE_D3D12
        // The hidden DXGI probe always uses Present(0,0) + a fence per frame.
        constexpr bool disabled=true;
#else
        auto swap=reinterpret_cast<BOOL(WINAPI*)(int)>(wglGetProcAddress("wglSwapIntervalEXT"));
        bool disabled=uintptr_t(swap)>3 && uintptr_t(swap)!=UINTPTR_MAX && swap(0);
#endif
        std::cerr<<"FRAME swapZero="<<disabled<<"\n";
        SendMessageW(win,WM_SETFOCUS,0,0);
    }
    ~FrameBudget() { BCryptDestroyHash(stream); }
    void begin(HWND win) {
        if (index==0) memory[0]=privateBytes();
        current=Clock::now();
        if (index==0) start=current;
        if (index==frames/2) memory[1]=privateBytes();
        // Fixed 60 Hz replay: one step per frame, no synthetic desktop input.
        // A reset precedes each 599-step square patrol; partial final cycles
        // are intentional. Only key transitions pass through the real HWND.
        constexpr char keys[]="DSAW";
#ifdef BE_PROJECT_SPRITES
        constexpr int edge=40;
#else
        constexpr int edge=24;
#endif
        int at=(index+600)%600;
        WPARAM key=at ? keys[((at-1)/edge)%4] : 'R';
        if (index>=0 && index<frames && !at) ++resets;
        if (key!=held) {
            if (held) SendMessageW(win,WM_KEYUP,held,0);
            SendMessageW(win,WM_KEYDOWN,key,0);
            held=key;
        }
    }
    void hash(void* data,DWORD size) {
        if (BCryptHashData(stream,static_cast<BYTE*>(data),size,0)<0)
            throw std::runtime_error("Gameplay digest failed");
    }
    void pose(float* poses,Time before) {
        auto after=Clock::now();
        if (index>=0 && index<frames) {
            cpu+=ns(after,before);
            if (poses[4]!=x || poses[6]!=y) ++moves;
            hash(poses,68*sizeof(float));
#ifdef BE_PROJECT_SPRITES
            if (poses[2]!=0 || poses[0]!=index%600)
                throw std::runtime_error("Sprite simulation stalled or left play");
#endif
        }
        x=poses[4]; y=poses[6];
    }
    void batch(float* batch,int count,Time before) {
        auto after=Clock::now();
        if (index>=0 && index<frames) {
            spriteCpu+=ns(after,before);
            if (count>maxBatch) maxBatch=count;
            hash(&count,sizeof(count));
            hash(batch,count*8*sizeof(float));
        }
    }
    static void write(const void* data,DWORD len) {
        DWORD n=0;
        if (!WriteFile(GetStdHandle(STD_OUTPUT_HANDLE),data,len,&n,nullptr) || n!=len)
            throw std::runtime_error("Budget output failed");
    }
    bool finish(int w,int h,const std::vector<DWORD>& pixels) {
        auto after=Clock::now();
        if (index>=0 && index<frames) {
            samples[index]=ns(after,current);
            if (index+1==frames) {
                duration=ns(after,start);
                memory[2]=privateBytes();
            }
        }
        // Both readbacks, pipe transfers and reporting are outside timing.
        if (index>=frames) write(pixels.data(),DWORD(pixels.size()*sizeof(DWORD)));
        if (++index!=frames+2) return false;
        BYTE digest[32];
        if (BCryptFinishHash(stream,digest,32,0)<0) throw std::runtime_error("Digest finalization failed");
        std::string hex;
        for (BYTE b : digest) {
            constexpr char alphabet[]="0123456789abcdef";
            hex+=alphabet[b>>4]; hex+=alphabet[b&15];
        }
        std::cerr<<"FRAME width="<<w<<" height="<<h<<" frames="<<frames<<" warmup="<<warm
                 <<" durationNs="<<duration<<" simNs="<<cpu<<" spritesNs="<<spriteCpu
                 <<" moves="<<moves<<" resets="<<resets<<" maxBatch="<<maxBatch
                 <<" privateStart="<<memory[0]<<" privateMid="<<memory[1]<<" privateEnd="<<memory[2]
                 <<" stream="<<hex<<std::endl;
        write(samples.data(),DWORD(frames*sizeof(int64_t)));
        return true;
    }
};
'@
