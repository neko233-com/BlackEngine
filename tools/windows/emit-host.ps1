# Append only the selected presentation adapter to the temporary host unit.
param([Parameter(Mandatory)][string]$Unit,[switch]$Sprites,
      [ValidateSet('wgl','d3d12')][string]$GraphicsBackend='wgl')
$ErrorActionPreference = 'Stop'
& "$PSScriptRoot/emit-performance.ps1" -Unit $Unit
if ($GraphicsBackend -eq 'd3d12') {
    & "$PSScriptRoot/emit-d3d12.ps1" -Unit $Unit
    & "$PSScriptRoot/emit-recovery.ps1" -Unit $Unit
} else {
    & "$PSScriptRoot/emit-wgl.ps1" -Unit $Unit -Sprites:$Sprites
}
Add-Content -LiteralPath $Unit -Encoding utf8NoBOM -Value @'

#include <windows.h>
#include <bcrypt.h>
#pragma comment(lib, "bcrypt.lib")
#include <memory>
#ifdef BE_D3D12
#ifdef BE_STATIC_TWO_TEXTURES
static constexpr auto beArrayType = "D3D12_TWO_TEXTURE2D";
#else
static constexpr auto beArrayType = "D3D12_TEXTURE2DARRAY";
#endif
#else
using BePresentation = BeWGL;
static constexpr auto beArrayType = "GL_TEXTURE_2D_ARRAY";
#endif

// A different file ID detects atomic replacement even at the same byte length.
// Do not advance the stamp until the candidate has reached the GPU.
struct AssetFile {
    BY_HANDLE_FILE_INFORMATION last{};
    bool active = false;
    template<class Apply> void poll(const wchar_t* source, Apply apply, const char* watch=nullptr, BeWindowsState* state=nullptr) {
        wchar_t path[32768];
        DWORD n = ExpandEnvironmentStringsW(source,path,32768);
        if (!n || n>32768 || path[0]==L'%') return;
        HANDLE f = CreateFileW(path,GENERIC_READ,FILE_SHARE_READ | FILE_SHARE_DELETE,nullptr,OPEN_EXISTING,
                               FILE_ATTRIBUTE_NORMAL,nullptr);
        if (f == INVALID_HANDLE_VALUE) {
            DWORD error = GetLastError();
            if (active && (error==ERROR_FILE_NOT_FOUND || error==ERROR_PATH_NOT_FOUND) && apply(nullptr,0)) {
                active = false;
                if (watch && state) state->observe(watch,false,0,0,0);
            }
            return;
        }
        struct File { HANDLE h; ~File(){ CloseHandle(h); } } file{f};
        BY_HANDLE_FILE_INFORMATION meta{};
        if (GetFileType(f)!=FILE_TYPE_DISK || !GetFileInformationByHandle(f,&meta) ||
            meta.nFileSizeHigh || meta.nFileSizeLow%4) return;
        if (active && meta.nFileIndexHigh == last.nFileIndexHigh && meta.nFileIndexLow == last.nFileIndexLow &&
            meta.nFileSizeLow == last.nFileSizeLow && !CompareFileTime(&meta.ftLastWriteTime,&last.ftLastWriteTime)) return;
        // All CPU staging allocations precede GPU preparation. If the host
        // is out of memory, retain the current frame and retry on next poll.
        try {
            if (!apply(f,meta.nFileSizeLow)) return;
        } catch (const std::bad_alloc&) { return; }
        last = meta;
        active = true;
        if (watch && state) {
            int64_t stamp = (int64_t(meta.ftLastWriteTime.dwHighDateTime) << 32) |
                            int64_t(meta.ftLastWriteTime.dwLowDateTime);
            int64_t hash = (int64_t(meta.nFileIndexHigh) << 32) | int64_t(meta.nFileIndexLow);
            state->observe(watch,true,int64_t(meta.nFileSizeLow),stamp,hash);
        }
    }
};

static bool mesh_size(DWORD size) { return size>=216 && size<=138674680; }

// BE2 optional fixed-size prefix: decode once while staging CPU data.
// A table lives with its VBO, never in a separately reloadable file.
struct Behavior {
    struct Row { int id, primary, secondary, after, next, speed, rgb, lift; };
    int key{}, initial{}, count{};
    Row rows[12]{};
    const Row* find(int id) const {
        for (int i=0;i<count;++i) if (rows[i].id==id) return &rows[i];
        return nullptr;
    }
    size_t first() const { return key ? 120 : 21; }
    bool decode(const std::vector<float>& data) {
        if (data[21]!=-16777216.f) return true;
        if (data.size()<153) return false;
        for (int i=22;i<120;++i) {
            float v=data[i];
            if (!std::isfinite(v) || std::abs(v)>16777215.f || std::trunc(v)!=v) return false;
        }
        key=int(data[22]); initial=int(data[23]);
        if (key<1 || key>65535) return false;
        for (int i=24;i<120;i+=8) {
            const float* p=data.data()+i;
            if (!p[0]) {
                for (;i<120;++i) if (data[i]!=0) return false;
                break;
            }
            Row r{int(p[0]),int(p[1]),int(p[2]),int(p[3]),int(p[4]),int(p[5]),int(p[6]),int(p[7])};
            if (r.id<1 || r.id>65535 || (count && rows[count-1].id>=r.id) ||
                r.after<0 || r.after>65535 || bool(r.after)!=bool(r.next) ||
                std::abs(r.speed)>30 || r.rgb< -1 || std::abs(r.lift)>10000) return false;
            rows[count++]=r;
        }
        if (!find(initial)) return false;
        for (int i=0;i<count;++i) {
            const Row& r=rows[i];
            if ((r.primary && !find(r.primary)) || (r.secondary && !find(r.secondary)) ||
                (r.next && !find(r.next))) return false;
        }
        return true;
    }
};

// Bind the active camera/mesh generation to the Wang transition ABI.
// The native entry consumes ticks up to the first deadline; resolve the
// resulting row before handing the unconsumed budget back to Wang.
struct Playback {
    BeWindowsState& state;
    int key{};
    int64_t cursor{}, fraction{};
    int id() const { return int(cursor/360/65536); }
    void bind(const Behavior& b) {
        if (key!=b.key || (key && !b.find(id()))) {
            key=b.key;
            cursor=int64_t(b.initial)*65536*360;
            fraction=0;
        }
    }
    void step(const Behavior& b, int ticks, int event) {
        if (!key || (!ticks && !event)) return;
        do {
            const auto& r=*b.find(id());
            int64_t packed=state.step(cursor,ticks,event,r.after,r.next,r.primary,r.secondary,r.speed);
            cursor=packed/256;
            int left=int(packed%256);
            if (packed<0 || !b.find(id()) || (left && left>=ticks))
                throw std::runtime_error("Invalid Wang behavior step");
            ticks=left;
        } while (ticks);
    }
    void elapsed(const Behavior& b, int64_t ns) {
        if (!key || ns<=0) return;
        int64_t scaled=fraction+(ns>4000000000LL ? 4000000000LL : ns)*60;
        fraction=scaled%1000000000;
        step(b,int(scaled/1000000000),0);
    }
};

// Validate each triangle's flat binding before any GPU preparation.
// A zero return means no samples; negative means malformed.
static int required_layers(const std::vector<float>& out, Behavior& table) {
    if (out.size()<54 || out.size()>120+33*1048576 || !table.decode(out)) return -1;
    const size_t first=table.first();
    if ((out.size()-first)%33) return -1;
    int maximum=0;
    for (size_t i=0; i<out.size(); ++i) {
        if (i==21) i=first;
        const float x = out[i];
        if (!std::isfinite(x) || std::abs(x)>16777215.f) return -1;
        if (i>=first && (i-first)%11==6 && (x<0 || x!=std::trunc(x))) return -1;
        if (i>=first && (i-first)%11==10) {
            if (x<0 || x!=std::trunc(x)) return -1;
            if ((i-first-10)%33 && x!=out[i-11]) return -1;
            int actor=int(x)/1024, material=int(x)%1024;
            if (actor>16 || ((actor || material>1) && (material<256 || material>515))) return -1;
            int layer = material<2 ? material : (material-256)/4;
            if (layer>maximum) maximum=layer;
        }
    }
    return maximum;
}

static constexpr DWORD MAX_BE2_MESH = (21 + 33 * 65536) * 4;
static constexpr DWORD MAX_BEM3_MESH = 138674680;
static DWORD u32le(const BYTE* p) {
    return DWORD(p[0]) | (DWORD(p[1]) << 8) | (DWORD(p[2]) << 16) | (DWORD(p[3]) << 24);
}
static bool decode_mesh_bytes(const BYTE* src, DWORD size, std::vector<float>& out, Behavior& table) {
    if (!mesh_size(size)) return false;
    if (size>=4 && !std::memcmp(src,"BEM3",4)) {
        if (size>MAX_BEM3_MESH || u32le(src+4)!=1) return false;
        DWORD flags=u32le(src+8), chunks=u32le(src+12), tris=u32le(src+16);
        if ((flags!=0 && flags!=1) || u32le(src+20)!=0 ||
            chunks<1 || chunks>65536 || tris<1 || tris>1048576) return false;
        const DWORD prefix=flags==1 ? 120 : 21;
        const DWORD header=24 + prefix*4;
        if (size < header + chunks*4 + tris*132) return false;
        out.assign(prefix + tris*33, 0.f);
        std::memcpy(out.data(), src+24, prefix*4);
        DWORD at=header, done=0;
        for (DWORD c=0; c<chunks; ++c) {
            DWORD count=u32le(src+at); at+=4;
            if (count<1 || count>65536 || done+count>tris) return false;
            std::memcpy(out.data()+prefix+done*33, src+at, count*132);
            at += count*132; done += count;
        }
        if (done!=tris || at!=size) return false;
    } else {
        if (size>MAX_BE2_MESH || (size-84)%132) return false;
        out.resize(size/4);
        std::memcpy(out.data(), src, size);
    }
    return required_layers(out,table)>=0;
}

static bool read_single_layer_mesh(HANDLE file, DWORD size, std::vector<float>& out, Behavior& table) {
    if (!mesh_size(size)) return false;
    std::vector<BYTE> raw(size);
    DWORD n = 0;
    if (!ReadFile(file,raw.data(),size,&n,nullptr) || n!=size) return false;
    return decode_mesh_bytes(raw.data(),size,out,table);
}

struct TextureView {
    DWORD w{}, h{}, layers{};
    const BYTE* pixels = nullptr;
    bool bc7=false;
#ifdef BE_STATIC_TWO_TEXTURES
    DWORD w1{}, h1{};
    const BYTE* pixels1 = nullptr;
#endif
    bool decode(const BYTE* source,DWORD size,bool embedded=false) {
#ifdef BE_STATIC_TWO_TEXTURES
        // This experimental format is accepted only as the compiled-in RCDATA;
        // updates remain rejected by the unchanged signed-update format path.
        if (!embedded || !source || size<40 || size>50331680u || std::memcmp(source,"BTS1",4) || u32le(source+4)!=2) return false;
        w=u32le(source+8); h=u32le(source+12); DWORD n0=u32le(source+16);
        if (!w || !h || w>4096 || h>4096 || uint64_t(w)*h>8388608ull || n0!=uint64_t(w)*h*4) return false;
        uint64_t at=20ull+n0;
        if (at+12>size) return false;
        w1=u32le(source+at); h1=u32le(source+at+4); DWORD n1=u32le(source+at+8);
        if (!w1 || !h1 || w1>4096 || h1>4096 || uint64_t(w1)*h1>8388608ull ||
            uint64_t(w)*h+uint64_t(w1)*h1>12582912ull || n1!=uint64_t(w1)*h1*4 || at+12ull+n1!=size) return false;
        pixels=source+20; pixels1=source+at+12; layers=2; bc7=false;
        return true;
#else
        if (size<16 || size>16777228) return false;
        bc7=embedded && !std::memcmp(source,"BTB7",4);
        if (!std::memcmp(source,"BTX1",4)) {
            std::memcpy(&w,source+4,4);
            std::memcpy(&h,source+8,4);
            layers=1;
        } else if (bc7 || !std::memcmp(source,"BTX2",4)) {
            w=source[4]+256u*source[5];
            h=source[6]+256u*source[7];
            std::memcpy(&layers,source+8,4);
            if (layers<(bc7?1u:2u) || layers>64) return false;
        } else return false;
        if (!w || !h || w>2048 || h>2048 || w*h>4194304/layers) return false;
        if (size!=12+layers*(bc7 ? ((w+3)/4)*((h+3)/4)*16 : w*h*4)) return false;
#ifdef BE_PROJECT_SPRITES
        if (w!=512 || h!=512 || layers!=1) return false;
#endif
        pixels = source+12;
        return true;
#endif
    }

    unsigned prepare(BePresentation& gpu) const {
#ifdef BE_STATIC_TWO_TEXTURES
        return gpu.textureSet(w,h,pixels,w1,h1,pixels1);
#else
        return gpu.texture(w,h,layers,pixels,bc7);
#endif
    }
};

struct DetailMap {
    BePresentation& gpu;
    unsigned current = 0;
    int layers = 0;
    unsigned uploads = 0;
    const BYTE* embedded = nullptr;
    DWORD embeddedSize = 0;

    explicit DetailMap(BePresentation& device) : gpu(device) {
#ifdef BE_HAS_BASE_TEXTURE
        HRSRC id = FindResourceW(nullptr, MAKEINTRESOURCEW(301), MAKEINTRESOURCEW(10)); // RT_RCDATA
        if (!id) throw std::runtime_error("Missing bundled BE3 resource");
        embeddedSize = SizeofResource(nullptr,id);
        HGLOBAL bytes = LoadResource(nullptr,id);
        if (!bytes || !(embedded=static_cast<const BYTE*>(LockResource(bytes))))
            throw std::runtime_error("Unreadable bundled BE3 resource");
#endif
    }

    bool replace(HANDLE file, DWORD size, int required) {
        static const BYTE white[] = {'B','T','X','1',1,0,0,0,1,0,0,0,255,255,255,255};
        const BYTE* source = embedded ? embedded : white;
        if (!file) size = embedded ? embeddedSize : sizeof(white);
        DWORD maxBytes=16777228;
#ifdef BE_STATIC_TWO_TEXTURES
        if (!file) maxBytes=50331680;
#endif
        if (size<16 || size>maxBytes) return false;
        std::vector<BYTE> bytes(file ? size : 0);
        DWORD n;
        if (file && (!ReadFile(file,bytes.data(),size,&n,nullptr) || n!=size)) return false;
        TextureView view;
        if (!view.decode(file ? bytes.data() : source,size,!file) || required>int(view.layers)) return false;
        unsigned next = view.prepare(gpu);
        if (!next) { gpu.restoreTexture(current); return false; }
        gpu.dropTexture(current);
        current = next;
        layers = int(view.layers);
        ++uploads;
        return true;
    }
};

// Local BEP2/BEP3/BEP4/BEP5 is derived from a signed catalog by the installed updater.
// The unkeyed trailer guards against a torn or corrupt local copy, not forgery.
struct BundleId {
    DWORD version{};
    BYTE digest[32]{};
    float tint{};
#ifdef BE_PROJECT_GAME
    BYTE resources[32]{};
    BYTE speed{};
    bool configured=false;
    bool emitterConfigured=false;
    int32_t emitter[10]{};
    int32_t qualityTier=-1;
    uint32_t qualityMask=0;
    int32_t quality[14]{};
    const int32_t* settings() const { return emitterConfigured ? emitter : nullptr; }
    const int32_t* qualitySettings() const { return qualityTier>=0 ? quality : nullptr; }
#endif
};

struct BundleData {
    BundleId id;
    Behavior table;
    std::vector<BYTE> bytes;
    std::vector<float> mesh;
    TextureView texture;
    AudioBank::Ptr audio;

    bool reuse=false;
    bool load(HANDLE file, DWORD size, const BundleId& previous, bool active, bool probe) {
        if (size<56+216+16 || size>96+138674680+16777228+6291456) return false;
        DWORD offset=24;
        BYTE header[24];
        DWORD n, meshBytes, textureBytes, audioBytes;
        if (!ReadFile(file,header,24,&n,nullptr) || n!=24) return false;
        if (!std::memcmp(header,"BEP2",4)) {
            if (header[23]!=0) return false;
        }
#ifdef BE_PROJECT_GAME
        else if (!std::memcmp(header,"BEP3",4) || !std::memcmp(header,"BEP4",4) || !std::memcmp(header,"BEP5",4)) {
            id.configured=header[3]=='4' || header[3]=='5';
            id.emitterConfigured=header[3]=='4';
            if (id.configured) offset+=sizeof(id.emitter);
            if (header[3]=='5') offset+=64;
            id.speed=header[23];
            if (id.speed>4 || (header[3]!='5' && id.speed<1)) return false;
        }
#endif
        else return false;
        std::memcpy(&id.version,header+4,4);
        std::memcpy(&meshBytes,header+8,4);
        std::memcpy(&textureBytes,header+12,4);
        std::memcpy(&audioBytes,header+16,4);
        if (!id.version || id.version>2147483647 || id.version<previous.version ||
            !mesh_size(meshBytes) || textureBytes<16 || textureBytes>16777228 ||
            audioBytes>6291456 || size!=offset+32+meshBytes+textureBytes+audioBytes) return false;
        bytes.resize(size);
        std::memcpy(bytes.data(),header,24);
        if (!ReadFile(file,bytes.data()+24,size-24,&n,nullptr) || n!=size-24) return false;
        if (BCryptHash(BCRYPT_SHA256_ALG_HANDLE,nullptr,0,bytes.data(),size-32,id.digest,32)<0 ||
            std::memcmp(id.digest,bytes.data()+size-32,32) ||
            (id.version==previous.version && std::memcmp(id.digest,previous.digest,32))) return false;
        id.tint = float(header[20]*65536 + header[21]*256 + header[22]);
#ifdef BE_PROJECT_GAME
        // Only after checking the entire pack and version floor: ignore
        // magic, release number, speed and emitter when comparing assets.
        // Put the 16 stable header bytes directly before the payload so
        // switching between BEP3 and BEP4 also reuses resident resources.
        if (id.configured) {
            std::memcpy(id.emitter,bytes.data()+24,sizeof(id.emitter));
            if (header[3]=='5') {
                for (int i=0;i<10;++i) if (id.emitter[i]) { id.emitterConfigured=true; break; }
            }
#ifndef BE_PARTICLES
            // Even a disabled override must be canonical. This build has
            // no emitter constructor to reject a corrupt cache for us.
            constexpr int32_t lo[]={0,0,1,1,1,1,-1000000,-1000000,-1000000,0};
            constexpr int32_t hi[]={0,1,2147483646,4096,3600,3600,1000000,1000000,1000000,16777215};
            for (int i=0;i<10;++i) {
                if (!id.emitterConfigured && header[3]=='5' && id.emitter[i]==0) continue;
                if (id.emitter[i]<lo[i] || id.emitter[i]>hi[i]) return false;
            }
#endif
#ifdef BE_PROJECT_SPRITES
            if (id.emitterConfigured && id.emitter[1]!=1) return false;
#endif
            if (header[3]=='5') {
                std::memcpy(&id.qualityTier,bytes.data()+64,4);
                std::memcpy(&id.qualityMask,bytes.data()+68,4);
                std::memcpy(id.quality,bytes.data()+72,sizeof(id.quality));
                constexpr int32_t qlo[14]={50,256,1,0,0,0,0,0,25,25,0,0,0,30};
                constexpr int32_t qhi[14]={200,16384,4,1,65536,16384,16384,4,400,400,4,1048576,3,120};
                if (id.qualityTier<0 || id.qualityTier>3 || (id.qualityMask & ~0x3fffu)) return false;
                for (int i=0;i<14;++i) if (id.quality[i]<qlo[i] || id.quality[i]>qhi[i]) return false;
                if (id.quality[3] && (!id.quality[4] || !id.quality[5])) return false;
                if (id.quality[13]!=30 && id.quality[13]!=60 && id.quality[13]!=120) return false;
            }
        }
        bytes[23]=0;
        if (id.configured) std::memcpy(bytes.data()+offset-16,bytes.data()+8,16);
        if (BCryptHash(BCRYPT_SHA256_ALG_HANDLE,nullptr,0,bytes.data()+offset-16,size-offset-16,id.resources,32)<0)
            return false;
        reuse=active && !std::memcmp(id.resources,previous.resources,32);
        if (reuse) return true; // Previously validated, still resident.
#endif
        if (!decode_mesh_bytes(bytes.data()+offset,meshBytes,mesh,table)) return false;
        if (audioBytes && !(audio=AudioBank::decode(bytes.data()+offset+meshBytes+textureBytes,audioBytes,probe))) return false;
        int required=required_layers(mesh,table);
        return required>=0 && texture.decode(bytes.data()+offset+meshBytes,textureBytes) && required<=int(texture.layers);
    }
};

static void read_override(BeWindowsState& state) {
    wchar_t path[32768];
    DWORD n = ExpandEnvironmentStringsW(BE_CACHE L"active.rgb.txt", path, 32768);
    if (!n || n > 32768 || path[0] == L'%') return;
    HANDLE file = CreateFileW(path, GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
                              nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (file == INVALID_HANDLE_VALUE) {
        DWORD error = GetLastError();
        if (error == ERROR_FILE_NOT_FOUND || error == ERROR_PATH_NOT_FOUND)
            state.update("",true);
        return;
    }
    char data[9];
    BOOL ok = ReadFile(file, data, sizeof(data), &n, nullptr);
    CloseHandle(file);
    if (ok) state.update(std::string(data,n),false);
}

#ifdef BE_PROFILE_IDS
// Editor pacing is separate from gameplay's elapsed-time accumulator. A
// relative sleep rounded up to two Windows clock ticks can halve the rate.
class BeEditorPacer {
    using Clock=std::chrono::steady_clock;
    HANDLE timer=nullptr;
    bool tried=false;
    Clock::time_point deadline{};
public:
    ~BeEditorPacer(){ if (timer) CloseHandle(timer); }
    void wait(Clock::time_point start) {
        constexpr auto period=std::chrono::nanoseconds(16666667);
        if (!tried) {
            tried=true;
            constexpr DWORD highResolution=0x00000002;
            timer=CreateWaitableTimerExW(nullptr,nullptr,highResolution,TIMER_MODIFY_STATE|SYNCHRONIZE);
        }
        if (!timer) { std::this_thread::sleep_until(start+period); return; }
        // Preserve phase across ordinary scheduling jitter but not a stall,
        // hidden window or breakpoint. Never queue a series of catch-up swaps.
        if (deadline==Clock::time_point{} || start>=deadline+period) deadline=start;
        deadline+=period;
        const auto now=Clock::now();
        if (now>=deadline) { deadline=now; return; }
        LARGE_INTEGER due{};
        due.QuadPart=-(std::chrono::duration_cast<std::chrono::nanoseconds>(deadline-now).count()+99)/100;
        if (SetWaitableTimer(timer,&due,0,nullptr,nullptr,FALSE) &&
            WaitForSingleObject(timer,100)==WAIT_OBJECT_0) return;
        CloseHandle(timer);
        timer=nullptr;
        std::this_thread::sleep_until(deadline);
    }
};
#endif

#ifdef BE_PRESENTATION
#if !defined(BE_D3D12) || !defined(BE_PROJECT_GAME) || !defined(BE_POST)
#error Online presentation requires the D3D12 project player and its post pass.
#endif
static const char* bePresentationLocale() {
    const LANGID id=GetUserDefaultUILanguage();
    if (PRIMARYLANGID(id)!=LANG_CHINESE) return "en";
    const WORD region=SUBLANGID(id);
    return (region==SUBLANG_CHINESE_TRADITIONAL || region==SUBLANG_CHINESE_HONGKONG ||
            region==SUBLANG_CHINESE_MACAU) ? "zh-TW" : "zh-CN";
}
#endif

int WINAPI wWinMain(HINSTANCE app, HINSTANCE, PWSTR args, int show) try {
    bool probe = wcscmp(args, L"--verify") == 0;
#ifdef BE_PROJECT_GAME
    // Fixed gameplay vectors use the template mapping even when the author
    // disables every key. The normal --verify path exercises the actual map.
#if defined(BE_FRAME_COUNT) || defined(BE_MATRIX_COUNT)
    constexpr bool referenceKeys=true;
#else
    const bool referenceKeys=wcscmp(args,L"--verify-reference")==0;
    if (referenceKeys) probe=true;
#endif
#endif
#ifdef BE_SIGNED_CODE
    beSignedOnline=!probe && wcscmp(args,L"--preview")!=0;
#endif
#ifndef BE_PROFILE_IDS
    if (*args && !probe && wcscmp(args,L"--preview")) {
        std::cerr << "Unsupported Windows Wang Embed Player arguments\n";
        return 17;
    }
#endif
#ifdef BE_RECOVERY_PROBE
    if (!probe) return 15;
#endif
#ifdef BE_PROFILE_IDS
    PlayerProfile profile;
#ifdef BE_EDITOR_PLAY
    profile.open(probe);
#else
    if (*args && !probe && wcscmp(args,L"--preview")) profile.open(probe);
#endif
#endif
#if defined(BE_FRAME_COUNT) || defined(BE_MATRIX_COUNT)
    if (!probe) return 15;
    constexpr DWORD windowStyle = WS_POPUP;
#else
    constexpr DWORD windowStyle = WS_OVERLAPPEDWINDOW;
#endif
#ifdef BE_PROJECT_GAME
    if (wcscmp(args,L"--preview")==0) previewProfile();
#endif
    playerJournal.begin();
    PlayerAudio audio(probe);
#if defined(BE_PROJECT_GAME) && defined(BE_ADAPTIVE_DISPLAY) && !defined(BE_EDITOR_PLAY)
    if (!probe) { if (!BeEnableAdaptiveDpi()) BeWarnDpiFallback(); }
    else SetProcessDPIAware();
#else
    SetProcessDPIAware();
#endif
    WNDCLASSW wc{};
    wc.style = CS_OWNDC;
    wc.lpfnWndProc = playerWindow;
    wc.hInstance = app;
    wc.hIcon = LoadIconW(app,MAKEINTRESOURCEW(101));
    wc.hCursor = LoadCursorW(nullptr, MAKEINTRESOURCEW(32512));
    wc.lpszClassName = L"BlackEnginePlayer";
    if (!RegisterClassW(&wc)) return 2;
    RECT border{}, area{};
    if (!AdjustWindowRect(&border,windowStyle,FALSE)
        || !SystemParametersInfoW(SPI_GETWORKAREA,0,&area,0)) return 3;
    const int dx = border.right-border.left, dy = border.bottom-border.top;
    const double fitX = double(area.right-area.left-dx)/BE_WIDTH;
    const double fitY = double(area.bottom-area.top-dy)/BE_HEIGHT;
    const double fit = (std::min)(1.0,(std::min)(fitX,fitY));
#ifdef BE_PROJECT_GAME
    // In the hidden test session render and read the entire drawable.
#if defined(BE_FRAME_COUNT) || defined(BE_MATRIX_COUNT)
    constexpr int width=BE_WIDTH, height=BE_HEIGHT;
#else
    constexpr int width = BE_WIDTH<BE_HEIGHT ? 540 : 960;
    constexpr int height = BE_WIDTH<BE_HEIGHT ? 960 : 540;
#endif
    const int clientW = probe ? width : int(BE_WIDTH*fit);
    const int clientH = probe ? height : int(BE_HEIGHT*fit);
#else
    constexpr int width = 320, height = 180;
    const int clientW = probe ? 960 : int(BE_WIDTH*fit);
    const int clientH = probe ? 540 : int(BE_HEIGHT*fit);
#endif
    int outerX=area.left+(area.right-area.left-clientW-dx)/2;
    int outerY=area.top+(area.bottom-area.top-clientH-dy)/2;
    int outerW=clientW+dx, outerH=clientH+dy;
#if defined(BE_PROJECT_GAME) && defined(BE_ADAPTIVE_DISPLAY) && !defined(BE_EDITOR_PLAY)
    if (!probe) {
        // Create within the primary work area first, then measure the actual
        // non-client frame at this window's current DPI before fitting.
        outerX=area.left; outerY=area.top;
        outerW=area.right-area.left; outerH=area.bottom-area.top;
    }
#endif
    HWND win = CreateWindowW(wc.lpszClassName, L"BlackEngine Player", windowStyle,
        outerX,outerY,outerW,outerH, nullptr, nullptr, app, nullptr);
    if (!win) return 3;
#if defined(BE_PROJECT_GAME) && defined(BE_ADAPTIVE_DISPLAY) && !defined(BE_EDITOR_PLAY)
    if (!probe && !BeAdaptiveInitialWindow(win,area)) {
        DestroyWindow(win);
        throw std::runtime_error("Unable to fit the display work area. Viewport dimensions must be below 16384 pixels per axis.");
    }
#endif
    WindowInput input{audio};
#ifdef BE_PROJECT_GAME
    if (referenceKeys) {
        input.keyboard.map=ProjectKeyboard::standard;
        std::cerr<<"Keyboard: standard replay bindings\n";
    }
#endif
#ifdef BE_PROFILE_IDS
    input.editorSlot=profile.lock!=nullptr;
    input.linked=!profile.syncMode.empty();
    input.linkHost=input.linked && profile.id=="p1";
#endif
    SetWindowLongPtrW(win,GWLP_USERDATA,reinterpret_cast<LONG_PTR>(&input));
#if defined(BE_PROJECT_GAME) && defined(BE_ADAPTIVE_DISPLAY) && !defined(BE_EDITOR_PLAY)
    if (!probe) input.display.bind(win);
#endif

    BeWindowsState state;
    beLoadResource(state,314);
#ifdef BE_PROJECT_GAME
    ProjectSession project;
#ifdef BE_PROFILE_IDS
    profile.restore(project);
    std::unique_ptr<BeSyncSession> sync;
    if (input.linked) {
        project.step(0,0);
        sync=std::make_unique<BeSyncSession>(profile);
    }
#endif
#endif
#ifdef BE_PRESENTATION
    BeWindowsPresentation performanceData;
    performanceData.load(!probe && wcscmp(args,L"--preview")!=0,bePresentationLocale());
    const BePresentationFrame* performanceFrame=&performanceData.frame(0,0,0);
    int performanceSignals=0;
#endif
    auto presenter = std::make_unique<BePresentation>(win,probe);
    auto& gpu = *presenter;
#ifdef BE_D3D12
    playerJournal.record("d3d12");
#endif
    DetailMap detail(gpu);
    struct Geometry {
        Behavior table;
        unsigned vbo{};
        int vertices{};
        float uniforms[21]{};
    } independent, bundled;
    unsigned meshUploads=0;
    auto prepare = [&](Geometry& scene, const std::vector<float>& data, const Behavior& table) {
        size_t first=table.first();
        if (data.size()<first+33 || (data.size()-first)%33) return false;
        scene.table=table;
        scene.vertices = int((data.size()-first)/11);
#ifdef BE_PROJECT_SPRITES
        // Keep validating the graph's BE2, but never submit its 3D mesh.
        return true;
#else
        std::memcpy(scene.uniforms,data.data(),sizeof(scene.uniforms));
        scene.vbo=gpu.mesh(data.data()+first,(data.size()-first)*sizeof(float));
        if (!scene.vbo) return false;
        ++meshUploads;
        return true;
#endif
    };
    auto bind = [&](const Geometry& scene, unsigned map) {
        return gpu.bind(scene.vbo,map,scene.uniforms);
    };
    std::vector<float> embedded, candidate;
    {
        HRSRC id = FindResourceW(nullptr,MAKEINTRESOURCEW(303),MAKEINTRESOURCEW(10));
        if (!id) throw std::runtime_error("Missing bundled BE2 resource");
        DWORD size = SizeofResource(nullptr,id);
        if (!mesh_size(size)) throw std::runtime_error("Invalid bundled scene size");
        HGLOBAL handle = LoadResource(nullptr,id);
        const BYTE* source = handle ? static_cast<const BYTE*>(LockResource(handle)) : nullptr;
        if (!source || AudioBank::digest(source,size)!=BE_BASE_SCENE_SHA256)
            throw std::runtime_error("Bundled BE2 integrity failure");
        Behavior bundled;
        if (!decode_mesh_bytes(source,size,embedded,bundled))
            throw std::runtime_error("Invalid bundled scene mesh");
        if (probe) std::cerr<<"BE2/BEM3 resource=303 bytes="<<size<<" sha256="<<BE_BASE_SCENE_SHA256<<"\n";
    }
    Behavior defaults;
    const int embeddedLayers=required_layers(embedded,defaults);
    if (embeddedLayers<0 || !detail.replace(nullptr,0,embeddedLayers))
        throw std::runtime_error("Invalid embedded material or insufficient texture array depth");
    if (probe) std::cerr << "BE3 embedded bytes=" << detail.embeddedSize << "\nBE3 " << beArrayType << " depth="
                         << detail.layers << " required=" << embeddedLayers << std::endl;
    if (probe && detail.embedded)
        std::cerr << "BE3 embedded sha256=" << AudioBank::digest(detail.embedded,detail.embeddedSize) << std::endl;
    if (probe) std::cerr<<"BE2 embedded behavior="<<defaults.key<<"\n";
    if (!prepare(independent,embedded,defaults) || !bind(independent,detail.current))
        throw std::runtime_error("GPU scene upload failed");
    if (probe) std::cerr<<"BE2 embedded triangles="<<independent.vertices/3<<"\n";
    AssetFile mesh, texture, sound, pack;
    BundleId generation;
    unsigned bundleMap = 0;
    int commits = 0;
    auto restore = [&]() {
        if (!bind(pack.active ? bundled : independent,pack.active ? bundleMap : detail.current))
            throw std::runtime_error("GPU state restore failed");
    };
    auto applyBundle = [&](HANDLE file, DWORD size) {
        if (!file) {
            if (!bind(independent,detail.current)) { restore(); return false; }
#ifdef BE_PROJECT_GAME
            if (!project.installSettings(0,nullptr)) { restore(); return false; }
#endif
            gpu.dropMesh(bundled.vbo);
            gpu.dropTexture(bundleMap);
            bundled = {};
            bundleMap = 0;
            audio.selectBank(audio.independent);
            playerJournal.record("bundle-reset");
            return true;
        }
        BundleData data;
        if (!data.load(file,size,generation,pack.active,probe)) return false;
        if (pack.active && generation.version==data.id.version) return true;
#ifdef BE_PROJECT_GAME
        if (data.reuse) {
            if (!project.installSettings(data.id.speed,data.id.settings(),
                    data.id.qualityTier,data.id.qualityMask,data.id.qualitySettings())) return false;
            generation=data.id;
            ++commits;
            playerJournal.record("bundle-reused",generation.version);
            if (probe) std::cerr<<"BE4 active="<<generation.version<<"\nBE4 reused speed="<<int(generation.speed)<<"\n";
            if (probe && data.id.qualityTier>=0)
                std::cerr<<"BE4 quality tier="<<int(data.id.qualityTier)<<" mask="<<data.id.qualityMask<<"\n";
            return true;
        }
#endif
        // Never write into the live VBO or texture. The next draw observes
        // either all three new assets or the complete previous generation.
        Geometry staged;
        unsigned map = prepare(staged,data.mesh,data.table) ? data.texture.prepare(gpu) : 0;
        bool ready=map && bind(staged,map);
#ifdef BE_PROJECT_GAME
        // Apply settings on the render thread only after the last
        // fallible resource operation and before simulating the next tick.
        if (ready) ready=project.installSettings(data.id.speed,data.id.settings(),
            data.id.qualityTier,data.id.qualityMask,data.id.qualitySettings());
#endif
        if (!ready) {
            restore();
            gpu.dropMesh(staged.vbo);
            gpu.dropTexture(map);
            return false;
        }
        gpu.dropMesh(bundled.vbo);
        gpu.dropTexture(bundleMap);
        bundled = staged;
        bundleMap = map;
        generation = data.id;
        audio.selectBank(data.audio ? data.audio : audio.base);
        ++commits;
        playerJournal.record("bundle",generation.version);
        if (probe) std::cerr << "BE4 active=" << generation.version << "\nBE4 texture depth=" << data.texture.layers << std::endl;
        return true;
    };
    auto pollIndependent = [&]() {
        read_override(state);
        mesh.poll(BE_CACHE L"active.bemesh", [&](HANDLE file, DWORD size) {
            Behavior incoming;
            if (file && !read_single_layer_mesh(file,size,candidate,incoming)) return false;
            Geometry staged;
            if (!prepare(staged,file ? candidate : embedded,file ? incoming : defaults) || !bind(staged,detail.current)) {
                restore();
                gpu.dropMesh(staged.vbo);
                return false;
            }
            gpu.dropMesh(independent.vbo);
            independent = staged;
            return true;
        }, "active.bemesh", &state);
        texture.poll(BE_CACHE L"active.betex", [&](HANDLE file, DWORD size) {
            // Independent geometry is restricted to layer 0/1, so the
            // embedded fallback and every valid array satisfy it.
            return detail.replace(file,size,1);
        }, "active.betex", &state);
        sound.poll(BE_CACHE L"active.beaudio", [&](HANDLE file, DWORD size) {
            return audio.replace(file,size);
        }, "active.beaudio", &state);
    };
    std::vector<DWORD> pixels(probe ? width*height : 0);
    int initialShow=probe ? SW_HIDE : show;
#ifdef BE_EDITOR_PLAY
    initialShow=SW_HIDE; // Editor shows the child after validating and docking it.
#elif defined(BE_PROFILE_IDS)
    if (sync && initialShow!=SW_HIDE) initialShow=SW_SHOWNOACTIVATE;
#endif
    ShowWindow(win,initialShow);
    using Clock = std::chrono::steady_clock;
    auto start = Clock::now(), nextRead = start, last = start;
    Playback machine{state}; // First bind only after polling the offline generation.
#ifdef BE_PROFILE_IDS
    BePerformanceStream performance;
    BeEditorPacer editorPacer;
    auto updateSync=[&] {
#ifndef BE_PROJECT_SPRITES
        const int previous=sync->tick;
#endif
        sync->update(win,input,project);
#ifndef BE_PROJECT_SPRITES
        // A hidden seat still consumes ordered frames. Neither wall time
        // nor repeated hold messages may animate its behavior table.
        if (previous!=sync->tick) {
            machine.bind(independent.table);
            machine.step(independent.table,1,0);
        }
#endif
    };
#endif
    int64_t probeNs=0;
    int remaining = 0;
    char token = 0;
#ifdef BE_PROJECT_GAME
    BYTE keyEvent[2]{};
    SystemGamepad gamepad;
    BYTE padEvent[14]{};
    bool checkedPad=false;
#ifdef BE_PROJECT_SPRITES
    // --verify only: M, phase byte (move/down/up), x:u16le, y:u16le.
    // A tap on a UI region consumes the down without starting a drag.
    BYTE pointerEvent[5]{};
    bool pointerHeld=false;
#endif
#endif
#ifdef BE_MATRIX_COUNT
    ReplayMatrix matrix;
    remaining=1;
#elif defined(BE_FRAME_COUNT)
    FrameBudget budget(win);
    input.resetClock=false;
    remaining=budget.total;
#endif
    while (IsWindow(win)) {
#ifdef BE_PROFILE_IDS
        if (performance.active()) performance.hostStart=Clock::now();
#endif
#ifdef BE_FRAME_COUNT
        budget.begin(win);
#endif
        MSG msg{};
        while (PeekMessageW(&msg, nullptr, 0, 0, PM_REMOVE)) {
#ifdef BE_PROFILE_IDS
            // Escape is handled by this loop, not by playerWindow.
            if (input.keyboardBlocked && msg.message==WM_KEYDOWN && msg.wParam==VK_ESCAPE) continue;
#endif
#ifdef BE_PRESENTATION
            if (msg.message==WM_KILLFOCUS) performanceSignals=0;
            if (performanceFrame->active && !performanceFrame->finished && msg.message==WM_KEYDOWN &&
                (msg.wParam==VK_RETURN || (msg.wParam==VK_ESCAPE && GetKeyState(VK_SHIFT)>=0))) {
                if (!(msg.lParam & (1LL<<30))) performanceSignals|=msg.wParam==VK_RETURN ? 1 : 2;
                continue;
            }
#endif
            if (msg.message == WM_KEYDOWN && msg.wParam == VK_ESCAPE) {
#ifdef BE_PLAYER_POSITION_HUD
                // A held key produces repeated WM_KEYDOWN records. Consume
                // them so the modal cannot reopen after dismissing it.
                if (msg.lParam & (1LL << 30)) continue;
                project.setPaused(win,input,true);
                const LANGID language=GetUserDefaultUILanguage();
                const bool traditional=PRIMARYLANGID(language)==LANG_CHINESE &&
                    (SUBLANGID(language)==SUBLANG_CHINESE_TRADITIONAL || SUBLANGID(language)==SUBLANG_CHINESE_HONGKONG ||
                     SUBLANGID(language)==SUBLANG_CHINESE_MACAU);
                const bool chinese=PRIMARYLANGID(language)==LANG_CHINESE;
                const wchar_t* message=traditional ? L"遊戲已暫停。選擇確定或按 Esc 繼續。" :
                    chinese ? L"游戏已暂停。选择确定或按 Esc 继续。" : L"Game paused. Select OK or press Esc to resume.";
                MessageBoxW(win,message,projectTitle,MB_OK | MB_ICONINFORMATION);
                project.setPaused(win,input,false);
                continue;
#else
                DestroyWindow(win);
                break;
#endif
            }
            if (msg.message == WM_QUIT) {
                DestroyWindow(win);
                break;
            }
            TranslateMessage(&msg);
            DispatchMessageW(&msg);
        }
        if (!IsWindow(win)) break;
        audio.reap();
        bool blocked=IsIconic(win) || (!probe && !IsWindowVisible(win));
        bool clockActive=audio.focused;
#ifdef BE_PROFILE_IDS
        if (input.editor && input.dock(win)!=input.editor) {
            if (sync) throw std::runtime_error("sync: editor detached");
            performance.detach();
            input.endInspection();
            input.editor=nullptr;
            input.controlsParent=nullptr;
            input.paused=false;
            input.blockKeyboard(false);
            audio.setMuted(false);
            input.presents={};
            input.steps=0;
            input.resetClock=true;
        }
        if (input.closeAfterSteps && !input.steps) { DestroyWindow(win); break; }
        if (input.editor) {
            clockActive=true;
            if (!sync && input.controlsParent==input.editor) performance.attach();
            blocked=blocked || IsIconic(input.editor);
            if (input.steps) blocked=false;
        }
        auto* perf=performance.active() ? &performance : nullptr;
#endif
        if (blocked) {
            input.resetClock=true;
#ifdef BE_PROFILE_IDS
            if (sync) {
                // Changing Editor tabs hides both child windows. It must not
                // strand an acknowledgement or advance just one seat.
                auto until=Clock::now()+std::chrono::microseconds(16667);
                input.keyboard.clear();
                input.clearTaps();
                input.pad.clear();
                updateSync();
                std::this_thread::sleep_until(until);
                continue;
            }
#endif
            WaitMessage();
            continue;
        }
        auto now = Clock::now();
#ifdef BE_PROFILE_IDS
        if (input.inspectPass && !sync) {
            const auto id=input.inspectFrame;
            const int pass=input.inspectPass;
            RECT viewport{};
            const bool ok=perf && GetClientRect(win,&viewport) &&
                perf->replay(gpu,id,pass,viewport.right,viewport.bottom,
                             pack.active ? bundleMap : detail.current,
                             pack.active ? bundled.vbo : independent.vbo,
                             commits,meshUploads,detail.uploads);
            if (ok) input.presents.record();
            // SwapBuffers/Present may have dispatched a newer request.
            if (input.inspectFrame==id && input.inspectPass==pass) {
                if (ok) input.inspectResult=id*8+pass;
                else input.endInspection(-1);
            }
            input.clearTaps(); input.count=0; input.resetClock=true;
            last=now;
            editorPacer.wait(now);
            continue;
        }
#endif
        int64_t elapsed=std::chrono::duration_cast<std::chrono::nanoseconds>(now-last).count();
        last=now;
        if (probe) elapsed=remaining ? (token=='U' ? 133333334 : 16666667) : (token=='T' ? probeNs : 0);
#ifdef BE_PROFILE_IDS
        if (sync) elapsed=0;
        else elapsed=input.scaledElapsed(elapsed);
#endif
#ifndef BE_PROJECT_SPRITES
        if (!input.resetClock && clockActive)
            machine.elapsed(pack.active ? bundled.table : independent.table,elapsed);
#endif
#if defined(BE_PROFILE_IDS) && !defined(BE_EDITOR_PLAY)
        // Both seats use the pinned build. Per-account caches can carry
        // different authorized game speeds, scenes and textures.
        if (!sync)
#endif
        if (now >= nextRead || (probe && !remaining)) {
            pack.poll(BE_CACHE L"active.bepack",applyBundle,"active.bepack",&state);
            if (!pack.active && embeddedLayers<=1) pollIndependent();
#ifdef BE_HOT_SCHEMA
            project.code.poll(win);
#endif
            nextRead = now + std::chrono::seconds(1);
        }
#if defined(BE_PROFILE_IDS) && !defined(BE_PROJECT_SPRITES)
        if (input.paused || input.steps) machine.fraction=0;
        if (input.steps) {
            const auto& table=pack.active ? bundled.table : independent.table;
            machine.bind(table);
            machine.step(table,1,0);
        }
#endif
#ifdef BE_PROJECT_GAME
        if (!probe) gamepad.update(input.pad,win,input.audio.focused);
        else if (token=='X' || token=='Y') {
            // Hidden verifier only: check the real OS export once, discard
            // its state, and replay deterministic synthetic samples instead.
            if (!checkedPad) {
                if (!gamepad.get) return 16;
                XINPUT_STATE unused{};
                const auto result=gamepad.get(0,&unused);
                if (result!=ERROR_SUCCESS && result!=ERROR_DEVICE_NOT_CONNECTED) return 16;
                std::cerr<<"XInput system API checked; simulated input only\n";
                checkedPad=true;
            }
            input.pad.poll(input.audio.focused && (padEvent[1]&1),padEvent[1]&2,
                [&](DWORD i,XINPUT_STATE& data) {
                    if (padEvent[0]!=i) return false;
                    auto& p=data.Gamepad;
                    std::memcpy(&p.wButtons,padEvent+2,2);
                    std::memcpy(&p.sThumbLX,padEvent+4,2);
                    std::memcpy(&p.sThumbLY,padEvent+6,2);
                    if (token=='Y') {
                        p.bLeftTrigger=padEvent[8]; p.bRightTrigger=padEvent[9];
                        std::memcpy(&p.sThumbRX,padEvent+10,2);
                        std::memcpy(&p.sThumbRY,padEvent+12,2);
                    }
                    return true;
                });
        }
#ifdef BE_FRAME_COUNT
        auto simStart=Clock::now();
#endif
#ifdef BE_PRESENTATION
        int performanceTicks=0;
#endif
#ifdef BE_MATRIX_COUNT
        matrix.replay(win,input,project);
#elif defined(BE_PROFILE_IDS)
        if (sync) {
#ifdef BE_PRESENTATION
            const int previous=sync->tick;
#endif
            updateSync();
#ifdef BE_PRESENTATION
            performanceTicks=(std::clamp)(sync->tick-previous,0,8);
#endif
        }
        else {
            if (perf) perf->simStart=Clock::now();
            int ticks=project.frame(win,input,elapsed,probe && remaining<=1);
#ifdef BE_PRESENTATION
            performanceTicks=ticks;
#endif
            if (perf) {
                perf->prepareStart=Clock::now();
                perf->ticks+=ticks;
            }
        }
#elif defined(BE_PRESENTATION)
        performanceTicks=project.frame(win,input,elapsed,probe && remaining<=1);
#else
        project.frame(win,input,elapsed,probe && remaining<=1);
#endif
#ifdef BE_PRESENTATION
        // A simulation step consumes pending edge input. Draw-only frames
        // can re-sample the current generation without advancing its clock.
        const auto score=project.poses[1];
        const int64_t factsScore=std::abs(score)<=16777215.0f ? int64_t(score) : 0;
        performanceFrame=&performanceData.frame(performanceTicks,performanceTicks ? performanceSignals : 0,factsScore);
        if (performanceTicks) performanceSignals=0;
#endif
#ifdef BE_FRAME_COUNT
        budget.pose(project.poses,simStart);
#endif
#endif
        input.resetClock=false;
        if (probe && token && token!='B' && token!='U' && token!='+' && token!='T') {
            // Exercise the actual window procedure without global input,
            // activating a window or changing focus on the user's desktop.
            switch (token) {
                case 'A': SendMessageW(win,WM_SETFOCUS,0,0); break;
                case 'F':
#ifdef BE_PROJECT_SPRITES
                    pointerHeld=false;
#endif
                    SendMessageW(win,WM_KILLFOCUS,0,0); break;
#ifdef BE_PROJECT_SPRITES
                case 'M': {
                    const unsigned phase=pointerEvent[0];
                    const int x=int(pointerEvent[1]) | int(pointerEvent[2])<<8;
                    const int y=int(pointerEvent[3]) | int(pointerEvent[4])<<8;
                    RECT client{};
                    if (wcscmp(args,L"--verify") || IsWindowVisible(win) || GetParent(win) ||
                        !input.audio.focused || !GetClientRect(win,&client) ||
                        x>=client.right || y>=client.bottom || x>32767 || y>32767 ||
                        (input.dragging && !pointerHeld) || phase>2 ||
                        (phase==1 && pointerHeld) || (phase==2 && !pointerHeld)) return 17;
                    if (phase) pointerHeld=phase==1;
                    const UINT message=phase==1 ? WM_LBUTTONDOWN : phase==2 ? WM_LBUTTONUP : WM_MOUSEMOVE;
                    SendMessageW(win,message,pointerHeld ? MK_LBUTTON : 0,MAKELPARAM(x,y));
                    // Report the window procedure's actual drag and pending
                    // actions. The next T command reports the consumed mask.
                    std::cerr<<"POINTER phase="<<phase<<" x="<<x<<" y="<<y
                             <<" dragging="<<int(input.dragging)<<" drag="<<input.drag
                             <<" taps="<<input.taps<<" originX="<<input.origin.x
                             <<" originY="<<input.origin.y<<"\n";
                    break;
                }
                case 'J':
                    if (pointerHeld) return 17;
                    SendMessageW(win,WM_LBUTTONDOWN,MK_LBUTTON,MAKELPARAM(width/2,height/2));
                    SendMessageW(win,WM_MOUSEMOVE,MK_LBUTTON,MAKELPARAM(width/4,height/2));
                    SendMessageW(win,WM_LBUTTONUP,0,MAKELPARAM(width/4,height/2));
                    break;
                case 'H':
                    if (pointerHeld) return 17;
                    SendMessageW(win,WM_LBUTTONDOWN,MK_LBUTTON,MAKELPARAM(width-20,20));
                    SendMessageW(win,WM_LBUTTONUP,0,MAKELPARAM(width-20,20));
                    break;
#endif
#ifdef BE_PROJECT_GAME
                case 'K': SendMessageW(win,keyEvent[1] ? WM_KEYDOWN : WM_KEYUP,keyEvent[0],0); break;
                case 'X': case 'Y': break; // sampled immediately before the simulation
#endif
                case 'S': SendMessageW(win,WM_KEYDOWN,VK_SPACE,0); break;
                case '2': SendMessageW(win,WM_KEYDOWN,'2',0); break;
                case 'L':
#ifdef BE_PROJECT_SPRITES
                    if (pointerHeld) return 17;
#endif
                    SendMessageW(win,WM_LBUTTONDOWN,MK_LBUTTON,0); break;
                case 'R': SendMessageW(win,WM_RBUTTONDOWN,MK_RBUTTON,0); break;
                case 'W':
                    for (int i=0; i<600 && audio.reap(); ++i) Sleep(10);
                    break;
                default: return 13;
            }
            if (token=='S' || token=='2' || token=='L' || token=='R') Sleep(50);
            audio.reap(true);
            input.resetClock=false; // Injected focus change occurs at this exact simulated timestamp.
        }
#ifndef BE_PROJECT_SPRITES
        auto ms = std::chrono::duration_cast<std::chrono::milliseconds>(now-start).count();
        const Geometry& scene = pack.active ? bundled : independent;
        machine.bind(scene.table);
        for (int i=0;i<input.count;++i) machine.step(scene.table,0,input.events[i]);
#endif
        input.count=0;
        RECT r{};
        if (!GetClientRect(win, &r)) return 7;
        int w = probe ? width : r.right, h = probe ? height : r.bottom;
        if (!w || !h) {
#ifdef BE_PROFILE_IDS
            if (sync) { Sleep(16); continue; }
            if (input.steps || input.closeAfterSteps) continue;
#endif
            WaitMessage(); continue;
        }
#if defined(BE_PROJECT_GAME) && defined(BE_ADAPTIVE_DISPLAY) && !defined(BE_EDITOR_PLAY)
        if (w>=16384 || h>=16384) throw std::runtime_error("Display viewport exceeds the supported 16383 pixels per axis; resize the window.");
#endif
        // Shared frame layout in floats: vp[16], sun[4], frame[4],
        // actor poses[17][4], lift, fit and viewport[2].
        float constants[96]{};
#ifdef BE_D3D12
        float indirect=0;
#endif
        constants[94]=float(w); constants[95]=float(h);
        unsigned map=pack.active ? bundleMap : detail.current;
#ifdef BE_FRAME_COUNT
        const bool readback=remaining<=2;
#else
        const bool readback=probe && remaining<=1;
#endif
        void* capture=readback ? pixels.data() : nullptr;
#ifdef BE_PROJECT_GAME
        if (probe && (w!=r.right || h!=r.bottom)) throw std::runtime_error("Project probe drawable mismatch");
#endif
#ifdef BE_PROJECT_SPRITES
#ifdef BE_FRAME_COUNT
        auto spriteStart=Clock::now();
#endif
        const int count=project.code.sprites(project.code.game,w,h,project.instances);
        if (count<1 || count>1024) throw std::runtime_error("Invalid Wang sprite batch");
#ifdef BE_FRAME_COUNT
        budget.batch(project.instances,count,spriteStart);
#endif
        const unsigned drawMesh=0;
        const int drawCount=count;
        const float* drawInstances=project.instances;
        if (probe && remaining<=1)
            std::cerr<<"SPRITES count="<<count<<" width="<<w<<" height="<<h<<"\n";
#else
        float tint = pack.active ? generation.tint : float(state.color());
        float offset=0, angle;
        if (machine.key) {
            const auto& row=*scene.table.find(machine.id());
            angle=float((machine.cursor%360)*(3.141592653589793/180.));
            offset=row.lift/1000.f;
            if (row.rgb>=0) tint=float(row.rgb);
            if (probe && remaining<=1)
                std::cerr<<"BE2 machine key="<<machine.key<<" id="<<row.id<<" age="<<machine.cursor/360%65536
                         <<" phase="<<machine.cursor%360<<" rgb="<<row.rgb<<" lift="<<row.lift
                         <<" triangles="<<scene.vertices/3<<"\n";
        } else {
#ifdef BE_PROJECT_GAME
            angle=float(project.phase*(3.141592653589793/180.));
#else
            angle=state.angle(probe ? (remaining ? (121-remaining)*17 : 0) : ms);
#endif
        }
        std::memcpy(constants,scene.uniforms,21*sizeof(float));
        constants[21]=float(h)/w;
        constants[22]=angle;
        constants[23]=tint;
#ifdef BE_PROJECT_GAME
        std::memcpy(constants+24,project.poses,sizeof(project.poses));
        constants[93]=(std::min)(1.f,float(w)/h);
#ifdef BE_PRESENTATION
        if (performanceFrame->active && !performanceFrame->finished) {
            std::copy_n(std::data(performanceFrame->camera),16,constants);
            constants[24]=0; // The authored view replaces the game's yaw.
            constants[93]=0; // Keep only the normal drawable aspect conversion.
        }
#endif
#if defined(BE_D3D12) && !defined(BE_HOT_SCHEMA)
        indirect=static_cast<BeGameOwner*>(project.code.game)->indirect;
#endif
#endif
        constants[92]=offset;
        const unsigned drawMesh=scene.vbo;
        const int drawCount=scene.vertices;
        const float* drawInstances=nullptr;
#endif
#ifdef BE_PARTICLES
        const auto& drawFx=project.particles->prepare(constants,probe && readback);
#endif
#ifdef BE_PLAYER_HUD
        SYSTEMTIME t{}; GetLocalTime(&t);
        const auto date=t.wYear*100000000LL+t.wMonth*1000000LL+t.wDay*10000LL+t.wHour*100LL+t.wMinute;
        const auto lang=GetUserDefaultUILanguage();
        const int64_t locale=PRIMARYLANGID(lang)!=LANG_CHINESE ? 0 : lang==0x804 || lang==0x1004 ? 1 : 2;
        const int64_t viewPacket=((locale*16384+w)*16384+h)*268435456LL+input.hudClick;
        input.hudClick=0;
        gpu.hud.update(static_cast<BeGameOwner*>(project.code.game)->hud(viewPacket,date),w,h,input.hudHits);
#endif
        const bool presented=gpu.draw(w,h,map,drawMesh,drawCount,constants,drawInstances,capture
#ifdef BE_PARTICLES
                 ,drawFx
#endif
#ifdef BE_PROFILE_IDS
                 ,perf
#endif
#ifdef BE_D3D12
                 ,indirect
#endif
#ifdef BE_PRESENTATION
                 ,performanceFrame
#endif
        );
#ifdef BE_PROFILE_IDS
        if (presented && input.editor) {
            input.presents.record();
            if (perf) {
                perf->remember(w,h,map,drawMesh,drawCount,constants,drawInstances,commits,meshUploads,detail.uploads
#ifdef BE_PARTICLES
                               ,drawFx
#endif
#ifdef BE_D3D12
                               ,indirect
#endif
                );
                perf->publish(w,h);
            }
        }
#else
        (void)presented;
#endif
#ifdef BE_D3D12
        if (gpu.takeRecovered()) last=Clock::now();
#endif
#ifdef BE_MATRIX_COUNT
        if (matrix.finish(pixels)) break;
#elif defined(BE_FRAME_COUNT)
        if (budget.finish(w,h,pixels)) break;
        --remaining;
#else
        if (probe) {
            if (remaining && --remaining > 0) continue;
            DWORD n;
            if (!WriteFile(GetStdHandle(STD_OUTPUT_HANDLE), pixels.data(), width*height*4, &n, nullptr)
                || n != width*height*4) return 11;
            if (!ReadFile(GetStdHandle(STD_INPUT_HANDLE), &token, 1, &n, nullptr) || !n) break;
            if (token == 'B') { remaining = 120; start = Clock::now(); }
#ifdef BE_PROJECT_SPRITES
            if (token == 'U') remaining=120; // 120 draws at 8 fixed ticks each.
            if (token == 'M') {
                if (wcscmp(args,L"--verify")) return 17;
                DWORD offset=0;
                while (offset<sizeof(pointerEvent)) {
                    if (!ReadFile(GetStdHandle(STD_INPUT_HANDLE),pointerEvent+offset,
                                  DWORD(sizeof(pointerEvent))-offset,&n,nullptr) || !n) return 17;
                    offset+=n;
                }
            }
#endif
            if (token == 'T' && (!ReadFile(GetStdHandle(STD_INPUT_HANDLE),&probeNs,8,&n,nullptr) || n!=8)) return 14;
#ifdef BE_PROJECT_GAME
            if (token == 'K' && (!ReadFile(GetStdHandle(STD_INPUT_HANDLE),keyEvent,2,&n,nullptr) || n!=2)) return 15;
            if (token == 'X' || token == 'Y') {
                const DWORD size=token=='X' ? 8 : sizeof(padEvent);
                if (!ReadFile(GetStdHandle(STD_INPUT_HANDLE),padEvent,size,&n,nullptr) || n!=size) return 16;
            }
#endif
        } else {
#ifdef BE_PROFILE_IDS
            if (input.editor && !sync && input.controlsParent==input.editor) editorPacer.wait(now);
            else
#endif
                std::this_thread::sleep_until(now + std::chrono::microseconds(16667));
        }
#endif
    }
#ifdef BE_PROFILE_IDS
    profile.save(project);
#endif
    if (probe) {
        int64_t watched = state.metric(0);
        int64_t reloads = state.metric(1);
        int64_t events = state.metric(2);
        std::cerr << "BE4 commits=" << commits << "\nBE3 uploads=" << detail.uploads
                  << "\nBE2 uploads="<<meshUploads<<"\nBE6 watched="<<watched<<" reloads="<<reloads
                  <<" events="<<events<<std::endl;
    }
    gpu.dropMesh(independent.vbo);
    gpu.dropMesh(bundled.vbo);
    gpu.dropTexture(bundleMap);
    gpu.dropTexture(detail.current);
    presenter.reset();
    if (IsWindow(win)) DestroyWindow(win);
    playerJournal.record("close",commits);
    return 0;
} catch (const std::exception& e) {
    if (!std::strncmp(e.what(),"sync:",5))
        playerJournal.record("sync-failed",12,reinterpret_cast<const BYTE*>(e.what()));
    playerJournal.record("error",12);
    if (!*args || wcscmp(args,L"--preview")==0) MessageBoxA(nullptr, e.what(), "BlackEngine Player", MB_ICONERROR);
    else std::cerr << e.what() << std::endl;
    return 12;
}
'@
