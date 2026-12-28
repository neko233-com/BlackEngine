#requires -Version 7.7
# Emit the platform-neutral Wang Embed boundary for the temporary Win32 host.
param([Parameter(Mandatory)][string]$Unit,[switch]$Game,[switch]$Sprites,[switch]$CoreOnly,
      [switch]$DebugConsole,[ValidateRange(0,15)][int]$LogMask=14,
      [System.Collections.IDictionary]$SignedCode,[switch]$ProtectedCore)
$ErrorActionPreference='Stop'
if ($Sprites -and !$Game) { throw 'The sprite profile requires gameplay WBC' }
if (($SignedCode -and (!$Game -or $CoreOnly)) -or ($ProtectedCore -and !$CoreOnly)) {
    throw 'A signed feed requires gameplay; protected ABI-only generation requires CoreOnly'
}
if ($SignedCode -and ($SignedCode.applicationId -cnotmatch '\A[a-z][a-z0-9]{0,31}(?:\.[a-z][a-z0-9]{0,31}){2,}\z' -or
    $SignedCode.channel -cnotmatch '\A[a-z][a-z0-9_-]{0,31}\z' -or $SignedCode.minimumEpoch -lt 1 -or
    $SignedCode.key -isnot [byte[]] -or $SignedCode.key.Length -ne 32 -or
    $SignedCode.url -cnotmatch '\Ahttps://[^\x00-\x20\x7f\\?#]+\z' -or $SignedCode.url.Length -gt 2048)) {
    throw 'Invalid protected Windows Player constants'
}
$source=@'
#ifdef _WIN32
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#endif
#include "WangEmbed.h"
#include <algorithm>
#include <atomic>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstdint>
#include <cstring>
#include <initializer_list>
#include <iostream>
#include <memory>
#include <new>
#include <stdexcept>
#include <string>
#include <thread>
#include <utility>
#include <vector>

class BeEmbed {
    WangEngine* engine=nullptr;
    static void error(void*,const WangError* e) noexcept {
        if (!e || !e->message) return;
        std::cerr << "Wang Embed " << e->code << ": ";
        std::cerr.write(e->message,(std::min)(e->message_len,size_t(4096))) << '\n';
    }
public:
    BeEmbed()=default;
    BeEmbed(const BeEmbed&)=delete;
    BeEmbed& operator=(const BeEmbed&)=delete;
    ~BeEmbed() { if (engine) wang_embed_shutdown(engine); }

    void load(const uint8_t* bytes,size_t size) {
        if (engine || !bytes || size<8 || size>16u*1024*1024 || std::memcmp(bytes,"WANGWBC1",8))
            throw std::runtime_error("Invalid packaged WBC image");
        if (wang_embed_abi_version()!=WANG_EMBED_ABI_VERSION)
            throw std::runtime_error("Wang Embed ABI mismatch");
        WangConfig config{};
        config.allow_ffi=0;
        config.allow_native_pointer=0;
        config.single_thread=1;
        config.error_cb=error;
        if (wang_embed_init(&config,&engine)!=WANG_OK || !engine ||
            wang_embed_load_bytecode(engine,bytes,size)!=WANG_OK)
            throw std::runtime_error("Cannot load packaged WBC image");
    }
#ifdef BE_SIGNED_CODE
    void protect(const WangProtectedUpdateConfig& config) {
        if (wang_embed_enable_signed_updates(engine,&config)!=WANG_OK ||
            !wang_embed_signed_update_epoch(engine))
            throw std::runtime_error("Cannot configure protected Wang Embed gameplay");
    }
    uint64_t updateEpoch() const { return wang_embed_signed_update_epoch(engine); }
    bool offer(const std::vector<uint8_t>& wire) {
        return !wire.empty() && wang_embed_apply_signed_update(engine,wire.data(),wire.size())==WANG_OK;
    }
#endif
    static WangValue integer(int64_t n) { WangValue v{}; v.kind=WANG_KIND_INT; v.i=n; return v; }
    static WangValue boolean(bool b) { WangValue v{}; v.kind=WANG_KIND_BOOL; v.i=b ? 1 : 0; return v; }
    static WangValue text(const std::string& s) { WangValue v{}; v.kind=WANG_KIND_STR; v.s=s.data(); v.s_len=s.size(); return v; }
    static WangValue handle(uint64_t h) { WangValue v{}; v.kind=WANG_KIND_HANDLE; v.u=h; return v; }

    WangValue call(const char* name,std::initializer_list<WangValue> args={}) {
        WangValue out{};
        if (wang_embed_call(engine,nullptr,0,name,std::strlen(name),args.size() ? args.begin() : nullptr,args.size(),&out)!=WANG_OK)
            throw std::runtime_error(std::string("Wang WBC call failed: ")+name);
        return out;
    }
    int64_t callInt(const char* name,std::initializer_list<WangValue> args={}) {
        const auto value=call(name,args);
        if (value.kind!=WANG_KIND_INT) throw std::runtime_error(std::string("Expected WBC integer from ")+name);
        return value.i;
    }
    bool setIntegerField(uint64_t object,const char* name,int64_t number) {
        const auto value=integer(number);
        return wang_embed_value_set_key(engine,object,name,std::strlen(name),&value)==WANG_OK;
    }
    static double numeric(const WangValue& value) {
        if (value.kind==WANG_KIND_FLOAT) return value.f;
        if (value.kind==WANG_KIND_INT) return double(value.i);
        if (value.kind==WANG_KIND_UINT) return double(value.u);
        throw std::runtime_error("Expected numeric WBC result");
    }
    uint64_t start(const char* name,std::initializer_list<WangValue> args={}) {
        const auto value=call(name,args);
        const auto result=wang_embed_result_handle(engine);
        if (!result || (value.kind!=WANG_KIND_OBJ && value.kind!=WANG_KIND_HANDLE))
            throw std::runtime_error("Wang WBC session handle unavailable");
        return result;
    }
    void release(uint64_t value) noexcept { if (value) wang_embed_value_release(engine,value); }
    template<class Take> size_t numbers(const char* name,std::initializer_list<WangValue> args,size_t capacity,Take take) {
        const auto value=call(name,args);
        const auto result=wang_embed_result_handle(engine);
        if (!result || (value.kind!=WANG_KIND_ARRAY && value.kind!=WANG_KIND_HANDLE))
            throw std::runtime_error("Wang WBC batch handle unavailable");
        return readNumbers(result,capacity,take);
    }
    template<class Take> size_t fieldNumbers(uint64_t parent,const char* name,size_t capacity,Take take) {
        uint64_t result=0;
        if (wang_embed_value_retain_key(engine,parent,name,std::strlen(name),&result)!=WANG_OK || !result)
            throw std::runtime_error(std::string("Wang WBC session buffer unavailable: ")+name);
        return readNumbers(result,capacity,take);
    }
private:
    template<class Take> size_t readNumbers(uint64_t result,size_t capacity,Take take) {
        struct Result {
            WangEngine* engine;
            uint64_t handle;
            ~Result() { wang_embed_value_release(engine,handle); }
        } release{engine,result};
        size_t length=0;
        if (wang_embed_value_len(engine,result,&length)!=WANG_OK || length>capacity)
            throw std::runtime_error("Invalid Wang WBC batch length");
        for (size_t i=0;i<length;++i) {
            WangValue item{};
            if (wang_embed_value_get_index(engine,result,i,&item)!=WANG_OK)
                throw std::runtime_error("Wang WBC batch item unavailable");
            const double number=numeric(item);
            if (!std::isfinite(number)) throw std::runtime_error("Non-finite Wang WBC batch item");
            take(i,number);
        }
        return length;
    }
};

struct BeWindowsState {
    BeEmbed embed;
    uint64_t session=0;
    int64_t tint=-1;
    void load(const uint8_t* bytes,size_t size) {
        embed.load(bytes,size);
        session=embed.start("WindowsInit");
    }
    void update(const std::string& data,bool missing) {
        tint=embed.callInt("WindowsNextColor",{embed.integer(tint),embed.text(data),embed.boolean(missing)});
    }
    void observe(const std::string& key,bool exists,int64_t bytes,int64_t stamp,int64_t hash) {
        embed.call("WindowsWatchObserve",{embed.handle(session),embed.text(key),embed.boolean(exists),
            embed.integer(bytes),embed.integer(stamp),embed.integer(hash)});
    }
    int64_t metric(int64_t which) { return embed.callInt("WindowsWatchMetric",{embed.handle(session),embed.integer(which)}); }
    int64_t color() const { return tint; }
    float angle(int64_t ms) { return float(embed.numeric(embed.call("WindowsAngle",{embed.integer(ms)}))); }
    int64_t step(int64_t cursor,int ticks,int event,int after,int next,int primary,int secondary,int speed) {
        return embed.callInt("WindowsStep",{embed.integer(cursor),embed.integer(ticks),embed.integer(event),
            embed.integer(after),embed.integer(next),embed.integer(primary),embed.integer(secondary),embed.integer(speed)});
    }
};

#if defined(_WIN32) && defined(BE_CONSOLE_MASK)
// Keep console input and output private to the explicitly enabled Player.
// A parent terminal is never cleared, hidden or reconfigured.
class DebugConsole {
    HWND window=nullptr;
    HANDLE output=INVALID_HANDLE_VALUE;
    int mask=BE_CONSOLE_MASK;
    bool down[6]{};
    bool pressed(int slot,int key) {
        const bool active=(GetAsyncKeyState(key)&0x8000)!=0;
        const bool edge=active && !down[slot];
        down[slot]=active;
        return edge;
    }
    void title() {
        const auto language=GetUserDefaultUILanguage();
        std::wstring text=L"Debug console   F10   C Clear  ";
        if (PRIMARYLANGID(language)==LANG_CHINESE)
            text=language==0x804 || language==0x1004 ? L"\u8c03\u8bd5\u63a7\u5236\u53f0   F10   C \u6e05\u7a7a  "
                : L"\u5075\u932f\u4e3b\u63a7\u53f0   F10   C \u6e05\u9664  ";
        const wchar_t* labels[]={L"1 debug",L"2 info",L"3 warn",L"4 error"};
        for(int i=0;i<4;i++) { text+=(mask&(1<<i))?L" [+] ":L" [-] ";text+=labels[i]; }
        SetConsoleTitleW(text.c_str());
    }
public:
    void open() {
        if (GetConsoleWindow() || !AllocConsole()) return;
        window=GetConsoleWindow();
        output=CreateFileW(L"CONOUT$",GENERIC_READ|GENERIC_WRITE,FILE_SHARE_WRITE|FILE_SHARE_READ,
                           nullptr,OPEN_EXISTING,0,nullptr);
        if (window) DeleteMenu(GetSystemMenu(window,FALSE),SC_CLOSE,MF_BYCOMMAND);
        title();
    }
    int poll() {
        if (!window) return mask;
        const auto active=GetForegroundWindow();
        DWORD pid=0;
        GetWindowThreadProcessId(active,&pid);
        if ((active==window || pid==GetCurrentProcessId()) && pressed(0,VK_F10))
            ShowWindow(window,IsWindowVisible(window)?SW_HIDE:SW_SHOW);
        if (active!=window) return mask;
        for(int i=0;i<4;i++) if (pressed(i+1,'1'+i)) { mask^=1<<i; title(); }
        if (pressed(5,'C')) {
            CONSOLE_SCREEN_BUFFER_INFO info{};
            if (GetConsoleScreenBufferInfo(output,&info)) {
                DWORD written;
                FillConsoleOutputCharacterW(output,L' ',DWORD(info.dwSize.X)*info.dwSize.Y,{0,0},&written);
                SetConsoleCursorPosition(output,{0,0});
            }
        }
        return mask;
    }
    void append(const std::wstring& text) {
        if(output==INVALID_HANDLE_VALUE) return;
        DWORD written;
        WriteConsoleW(output,text.data(),DWORD(text.size()),&written,nullptr);
    }
    ~DebugConsole(){ if(output!=INVALID_HANDLE_VALUE) CloseHandle(output); if(window) FreeConsole(); }
};
#endif

struct BeEmbeddedGame {
#ifdef BE_CONSOLE_MASK
    DebugConsole console;
#endif
    BeEmbed embed;
    uint64_t session=0;
    int64_t frameApi=0;
    const char* frameField;
    float batch[8192]{};
    bool hasLight=true, hasLogger=true;
    uint64_t hudHandle=0;
    bool hasHud=true;
    std::string hud(int64_t packet,int64_t now) {
        if (!hasHud) return {};
        if (!hudHandle) {
            try { hudHandle=embed.start("project_hud_open",{embed.integer(now)}); }
            catch(const std::runtime_error&) { hasHud=false; return {}; }
        }
        const auto frame=embed.call("project_hud",{embed.handle(session),embed.handle(hudHandle),embed.integer(packet)});
        if (frame.kind!=WANG_KIND_STR || !frame.s || frame.s_len>524288) return {};
        return std::string(frame.s,frame.s_len);
    }
    void flushLogs() {
        try {
            int mask=-1;
#ifdef BE_CONSOLE_MASK
            mask=console.poll();
#endif
            const auto logs=embed.call("project_logs",{embed.integer(mask)});
            if (logs.kind!=WANG_KIND_STR || !logs.s || !logs.s_len || logs.s_len>65536) return;
            std::fwrite(logs.s,1,logs.s_len,stderr);
#ifdef _WIN32
            std::wstring text(logs.s_len,L'\0');
            int n=MultiByteToWideChar(CP_UTF8,MB_ERR_INVALID_CHARS,logs.s,int(logs.s_len),&text[0],int(text.size()));
            if (n>0) {
                text.resize(n); OutputDebugStringW(text.c_str());
#ifdef BE_CONSOLE_MASK
                console.append(text);
#endif
            }
#endif
        } catch (const std::runtime_error&) { hasLogger=false; }
    }
    int64_t indirect=0;
    explicit BeEmbeddedGame(bool sprites) : frameField(sprites ? "info" : "poses") {}
    void load(const uint8_t* bytes,size_t size
#ifdef BE_SIGNED_CODE
              ,const WangProtectedUpdateConfig* trust=nullptr
#endif
    ) {
        embed.load(bytes,size);
#ifdef BE_SIGNED_CODE
        if (trust) embed.protect(*trust);
#endif
        frameApi=embed.callInt("project_frame_api");
        if (frameApi!=1 && frameApi!=2) throw std::runtime_error("Unsupported Wang gameplay frame ABI");
        session=embed.start("project_create");
#ifdef BE_CONSOLE_MASK
        console.open();
#endif
        if (!speed(0)) throw std::runtime_error("Wang gameplay session speed unavailable");
    }
    template<class Take> size_t sample(const char* name,const char* field,int32_t first,int32_t second,size_t capacity,Take take) {
        const std::initializer_list<WangValue> args={embed.handle(session),embed.integer(first),embed.integer(second)};
        if (frameApi==1) return embed.numbers(name,args,capacity,take);
        embed.call(name,args);
        return embed.fieldNumbers(session,field,capacity,take);
    }
    bool speed(int32_t value) {
        if (value<0 || value>4) return false;
        const auto selected=embed.callInt("project_speed",{embed.integer(value)});
        return selected>=1 && selected<=4 && embed.setIntegerField(session,"speed",selected);
    }
    bool frame(int32_t ticks,int32_t buttons,float* out68) {
        if (!out68 || ticks<0 || ticks>8 || buttons<0 || buttons>255) return false;
        const auto count=sample("project_frame",frameField,ticks,buttons,68,
            [&](size_t i,double value){
                if (std::abs(value)>16777215.0) throw std::runtime_error("Wang frame number out of range");
                batch[i]=float(value);
            });
        if (count!=68) return false;
        std::memcpy(out68,batch,68*sizeof(float));
        if (hasLogger) flushLogs();
        if (hasLight) {
            // Keep the optional GI sample on the same logic owner as the session.
            try {
                auto light=embed.callInt("project_light",{embed.handle(session)});
                indirect=(light>=0 && light<=0xffffff) ? light : 0;
            } catch (const std::runtime_error&) { hasLight=false; indirect=0; }
        }
        return true;
    }
    int32_t sprites(int32_t width,int32_t height,float* out8192) {
        if (!out8192 || width<1 || width>65536 || height<1 || height>65536) return -1;
        const auto count=sample("project_sprites","batch",width,height,8192,
            [&](size_t i,double v){
                bool valid=true;
                switch (i%8) {
                    case 4: valid=v>=0 && v<=4159 && v==std::floor(v) && (v<256 || v>=4096); break;
                    case 5: valid=v>=0 && v<=16777215 && v==std::floor(v); break;
                    case 6: valid=v>=0 && v<=1; break;
                    case 2: valid=v!=0 && std::abs(v)<=65536; break;
                    case 3: valid=v>0 && v<=65536; break;
                    default: valid=std::abs(v)<=65536; break;
                }
                if (!valid) throw std::runtime_error("Invalid Wang sprite batch item");
                batch[i]=float(v);
            });
        if (!count || count%8) return -1;
        std::memcpy(out8192,batch,count*sizeof(float));
        return int32_t(count/8);
    }
};
#include <condition_variable>
#include <exception>
#include <mutex>
#include <system_error>

// One producer, one outstanding command. Calls borrow pointers only until
// the return barrier. No per-frame allocation or re-entry into the UI pump.
class BeOwner {
    std::mutex lock;
    std::condition_variable wake;
    std::thread thread;
    bool closing=false;
    void* context=nullptr;
    void (*invoke)(void*)=nullptr;
    std::exception_ptr failure;

    void loop() {
        std::unique_lock<std::mutex> guard(lock);
        for (;;) {
            wake.wait(guard,[this]{return closing || invoke;});
            if (closing) return;
            guard.unlock();
            try { invoke(context); } catch (...) { failure=std::current_exception(); }
            guard.lock();
            context=nullptr;
            invoke=nullptr;
            wake.notify_one();
        }
    }
public:
    explicit BeOwner(bool independent) {
        if (independent) {
            try { thread=std::thread([this]{loop();}); }
            catch (const std::system_error&) { /* Run on caller if OS quota is exhausted. */ }
        }
    }
    bool active() const { return thread.joinable(); }
    ~BeOwner() {
        if (!active()) return;
        { std::lock_guard<std::mutex> guard(lock); closing=true; }
        wake.notify_one();
        thread.join();
    }
    template<class F> void sync(F fn) {
        if (!active()) { fn(); return; }
        std::unique_lock<std::mutex> guard(lock);
        if (invoke || closing || thread.get_id()==std::this_thread::get_id())
            throw std::runtime_error("Invalid player handoff");
        context=&fn;
        invoke=[](void* ctx){ (*static_cast<F*>(ctx))(); };
        wake.notify_one();
        wake.wait(guard,[this]{return !invoke;});
        if (failure) {
            auto error=failure;
            failure=nullptr;
            std::rethrow_exception(error);
        }
    }
};

#ifdef BE_SIGNED_CODE
// The transport owns no interpreter, session pointer or rendering state.
// One completed offer is dropped on replacement or moved at a tick boundary.
class BeCodeOffers {
    std::mutex lock;
    std::condition_variable wake;
    std::atomic<bool> closing{false};
    std::vector<uint8_t> pending;
    std::thread worker;
public:
    bool stopped() const { return closing.load(); }
    void stop() {
        { std::lock_guard<std::mutex> guard(lock); closing.store(true); }
        wake.notify_one();
        if (worker.joinable()) worker.join();
    }
    ~BeCodeOffers() { stop(); }
    template<class Fetch> void start(Fetch fetch) {
        worker=std::thread([this,fetch]{
            while (!stopped()) {
                try {
                    auto wire=fetch(*this);
                    if (!wire.empty()) {
                        std::lock_guard<std::mutex> guard(lock);
                        if (!stopped()) pending.swap(wire);
                    }
                } catch (const std::exception&) { std::cerr << "Signed WBC offer transport failed\n"; }
                std::unique_lock<std::mutex> guard(lock);
                wake.wait_for(guard,std::chrono::minutes(1),[this]{return stopped();});
            }
        });
    }
    std::vector<uint8_t> take() {
        std::vector<uint8_t> offer;
        std::unique_lock<std::mutex> guard(lock,std::try_to_lock);
        if (guard) offer.swap(pending);
        return offer;
    }
};
#endif

class BeGameOwner {
    BeOwner lane;
    std::unique_ptr<BeEmbeddedGame> game;
#ifdef BE_SIGNED_CODE
    BeCodeOffers offers;
    bool protectedGame=false;
#endif
public:
    float indirect=0;
    std::string hud(int64_t packet,int64_t now) {
        std::string out;
        lane.sync([&]{out=game->hud(packet,now);});
        return out;
    }
    BeGameOwner(bool sprites,bool separate) : lane(separate) {
        lane.sync([&]{ game=std::make_unique<BeEmbeddedGame>(sprites); });
    }
    ~BeGameOwner() {
#ifdef BE_SIGNED_CODE
        offers.stop();
#endif
        lane.sync([this]{ game.reset(); });
    }
    void load(const uint8_t* bytes,size_t count
#ifdef BE_SIGNED_CODE
              ,const WangProtectedUpdateConfig* trust=nullptr
#endif
    ) {
#ifdef BE_SIGNED_CODE
        lane.sync([&]{ game->load(bytes,count,trust); });
        protectedGame=trust!=nullptr;
#else
        lane.sync([&]{ game->load(bytes,count); });
#endif
    }
#ifdef BE_SIGNED_CODE
    template<class Fetch> void startOffers(Fetch fetch) {
        if (!protectedGame) throw std::runtime_error("Cannot start an unprotected WBC offer channel");
        offers.start(fetch);
    }
    // An explicit offer uses the same owner and applies before simulation.
    bool signedFrame(int32_t ticks,int32_t keys,float* out,const std::vector<uint8_t>& wire) {
        bool ok=false;
        lane.sync([&]{
            if (protectedGame && ticks>0 && ticks<=8 && keys>=0 && keys<=255 && out && !wire.empty()) {
                const auto before=game->embed.updateEpoch();
                const bool accepted=game->embed.offer(wire);
                const auto after=game->embed.updateEpoch();
                if (!after) throw std::runtime_error("Protected Wang Embed update custody unavailable");
                if (accepted && after>before) std::cerr << "Signed WBC accepted epoch " << after << '\n';
            }
            ok=game->frame(ticks,keys,out);
            indirect=float(game->indirect);
        });
        return ok;
    }
#endif
    bool speed(int32_t value) {
        bool ok=false;
        lane.sync([&]{ ok=game->speed(value); });
        return ok;
    }
    bool frame(int32_t ticks,int32_t keys,float* out) {
#ifdef BE_SIGNED_CODE
        if (protectedGame && ticks>0 && ticks<=8 && keys>=0 && keys<=255 && out) return signedFrame(ticks,keys,out,offers.take());
#endif
        bool ok=false;
        lane.sync([&]{ ok=game->frame(ticks,keys,out); indirect=float(game->indirect); });
        return ok;
    }
    int32_t sprites(int32_t width,int32_t height,float* out) {
        int32_t count=-1;
        lane.sync([&]{ count=game->sprites(width,height,out); });
        return count;
    }
};
'@
if ($DebugConsole -and $Game -and !$CoreOnly) { $source="#define BE_CONSOLE_MASK $LogMask`n"+$source }
if ($SignedCode -or $ProtectedCore) { $source="#define BE_SIGNED_CODE 1`n"+$source }
[IO.File]::WriteAllText($Unit,$source+[Environment]::NewLine)
if ($CoreOnly) { return }
Add-Content -LiteralPath $Unit -Encoding utf8NoBOM -Value @'

#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
static int beFrameOwners() {
    static const int lanes=[] {
        MEMORYSTATUSEX memory{};
        memory.dwLength=sizeof(memory);
        SYSTEM_POWER_STATUS power{};
        auto cpus=GetActiveProcessorCount(ALL_PROCESSOR_GROUPS);
        if (cpus<=1) return 1;
        if (GetSystemPowerStatus(&power) && power.SystemStatusFlag==1) return 2;
        return cpus>=6 && GlobalMemoryStatusEx(&memory) && (memory.ullTotalPhys>>20)>=6144 ? 3 : 2;
    }();
    return lanes;
}

template<class Runtime,class... Args> static void beLoadResource(Runtime& runtime,WORD id,Args&&... args) {
    auto resource=FindResourceW(nullptr,MAKEINTRESOURCEW(id),MAKEINTRESOURCEW(10));
    auto handle=resource ? LoadResource(nullptr,resource) : nullptr;
    const uint8_t* data=handle ? static_cast<const uint8_t*>(LockResource(handle)) : nullptr;
    if (!data) throw std::runtime_error("Missing packaged Wang WBC resource");
    runtime.load(data,SizeofResource(nullptr,resource),std::forward<Args>(args)...);
}
'@
if ($SignedCode) {
    $url=($SignedCode.url.ToCharArray() | ForEach-Object { [int]$_ }) -join ','
    $product=($SignedCode.applicationId.ToCharArray() | ForEach-Object { [int]$_ }) -join ','
    $channel=($SignedCode.channel.ToCharArray() | ForEach-Object { [int]$_ }) -join ','
    $key=$SignedCode.key -join ','
    $epoch=([long]$SignedCode.minimumEpoch).ToString([Globalization.CultureInfo]::InvariantCulture)
    Add-Content -LiteralPath $Unit -Encoding ascii -Value @"
static constexpr wchar_t beSignedEndpoint[]={$url,0};
static constexpr char beSignedApplication[]={$product,0};
static constexpr char beSignedChannel[]={$channel,0};
static constexpr uint8_t beSignedPublisher[]={${key}};
static constexpr uint64_t beSignedMinimumEpoch=${epoch}ULL;
"@
    Add-Content -LiteralPath $Unit -Encoding utf8NoBOM -Value @'
#include <array>
#include <iterator>
#include <winhttp.h>
#include <shlobj.h>

// A packaged update endpoint is HTTPS and has no credentials, query or
// fragment. This opt-in worker transmits no cookies, login or player data.
struct BeHttpHandle {
    HINTERNET value;
    explicit BeHttpHandle(HINTERNET handle) : value(handle) {}
    BeHttpHandle(const BeHttpHandle&)=delete;
    ~BeHttpHandle(){ if (value) WinHttpCloseHandle(value); }
};

static std::vector<uint8_t> beDownloadSignedWbc(const BeCodeOffers& owner) {
    constexpr size_t maximum=64u*1024u*1024u+256u;
    URL_COMPONENTS parts{};
    parts.dwStructSize=sizeof(parts);
    parts.dwSchemeLength=parts.dwHostNameLength=parts.dwUrlPathLength=parts.dwExtraInfoLength=
        parts.dwUserNameLength=parts.dwPasswordLength=DWORD(-1);
    if (!WinHttpCrackUrl(beSignedEndpoint,DWORD(std::size(beSignedEndpoint)-1),ICU_REJECT_USERPWD,&parts) ||
        parts.nScheme!=INTERNET_SCHEME_HTTPS || !parts.dwHostNameLength || parts.dwUserNameLength ||
        parts.dwPasswordLength || parts.dwExtraInfoLength) return {};
    const std::wstring host(parts.lpszHostName,parts.dwHostNameLength);
    const std::wstring path=parts.dwUrlPathLength ? std::wstring(parts.lpszUrlPath,parts.dwUrlPathLength) : L"/";
    const auto deadline=std::chrono::steady_clock::now()+std::chrono::seconds(25);
    const auto expired=[&]{return owner.stopped() || std::chrono::steady_clock::now()>=deadline;};
    BeHttpHandle http(WinHttpOpen(L"BlackEngine-Signed-WBC/1",WINHTTP_ACCESS_TYPE_NO_PROXY,
        WINHTTP_NO_PROXY_NAME,WINHTTP_NO_PROXY_BYPASS,0));
    if (!http.value || !WinHttpSetTimeouts(http.value,5000,5000,5000,5000) || expired()) return {};
    BeHttpHandle connection(WinHttpConnect(http.value,host.c_str(),parts.nPort,0));
    if (!connection.value || expired()) return {};
    BeHttpHandle request(WinHttpOpenRequest(connection.value,L"GET",path.c_str(),nullptr,WINHTTP_NO_REFERER,
        WINHTTP_DEFAULT_ACCEPT_TYPES,WINHTTP_FLAG_SECURE));
    if (!request.value || expired()) return {};
    DWORD disabled=WINHTTP_DISABLE_COOKIES|WINHTTP_DISABLE_AUTHENTICATION|WINHTTP_DISABLE_REDIRECTS;
    DWORD autoLogon=WINHTTP_AUTOLOGON_SECURITY_LEVEL_HIGH, noRedirect=WINHTTP_OPTION_REDIRECT_POLICY_NEVER;
    DWORD maxHeaders=65536;
    if (!WinHttpSetOption(request.value,WINHTTP_OPTION_DISABLE_FEATURE,&disabled,sizeof(disabled)) ||
        !WinHttpSetOption(request.value,WINHTTP_OPTION_AUTOLOGON_POLICY,&autoLogon,sizeof(autoLogon)) ||
        !WinHttpSetOption(request.value,WINHTTP_OPTION_REDIRECT_POLICY,&noRedirect,sizeof(noRedirect)) ||
        !WinHttpSetOption(request.value,WINHTTP_OPTION_MAX_RESPONSE_HEADER_SIZE,&maxHeaders,sizeof(maxHeaders)) ||
        !WinHttpSendRequest(request.value,WINHTTP_NO_ADDITIONAL_HEADERS,0,WINHTTP_NO_REQUEST_DATA,0,0,0) ||
        expired() || !WinHttpReceiveResponse(request.value,nullptr)) return {};
    DWORD status=0, length=sizeof(status);
    if (!WinHttpQueryHeaders(request.value,WINHTTP_QUERY_STATUS_CODE|WINHTTP_QUERY_FLAG_NUMBER,
            WINHTTP_HEADER_NAME_BY_INDEX,&status,&length,WINHTTP_NO_HEADER_INDEX) || status!=200) return {};
    std::array<uint8_t,65536> chunk{};
    std::vector<uint8_t> wire;
    while (!expired()) {
        DWORD count=0;
        if (!WinHttpReadData(request.value,chunk.data(),DWORD(chunk.size()),&count) ||
            count>chunk.size() || count>maximum-wire.size() || expired()) return {};
        if (!count) return wire;
        const auto required=wire.size()+count;
        if (required>wire.capacity()) wire.reserve((std::min)(maximum,(std::max)(required,wire.capacity()*2)));
        wire.insert(wire.end(),chunk.begin(),chunk.begin()+count);
    }
    return {};
}

static std::string beSignedDirectory() {
    const HRESULT com=CoInitializeEx(nullptr,COINIT_APARTMENTTHREADED);
    if (FAILED(com) && com!=RPC_E_CHANGED_MODE) throw std::runtime_error("Cannot open private WBC state location");
    struct ComLease { bool release; ~ComLease(){ if (release) CoUninitialize(); } } apartment{SUCCEEDED(com)};
    struct Folder { PWSTR value=nullptr; ~Folder(){ CoTaskMemFree(value); } } folder;
    if (FAILED(SHGetKnownFolderPath(FOLDERID_LocalAppData,0,nullptr,&folder.value)) || !folder.value || !*folder.value)
        throw std::runtime_error("Windows LocalAppData unavailable for protected WBC");
    std::wstring path(folder.value);
    const std::wstring application = L"app-" + std::wstring(beSignedApplication,beSignedApplication+sizeof(beSignedApplication)-1);
    const std::wstring channel = L"channel-" + std::wstring(beSignedChannel,beSignedChannel+sizeof(beSignedChannel)-1);
    const std::wstring parts[]={L"BlackEngine",L"SignedCode",application,channel};
    for (const auto& part:parts) {
        path.push_back(L'\\'); path+=part;
        if (!CreateDirectoryW(path.c_str(),nullptr) && GetLastError()!=ERROR_ALREADY_EXISTS)
            throw std::runtime_error("Cannot create private WBC state directory");
        const DWORD attributes=GetFileAttributesW(path.c_str());
        if (attributes==INVALID_FILE_ATTRIBUTES || !(attributes&FILE_ATTRIBUTE_DIRECTORY) || (attributes&FILE_ATTRIBUTE_REPARSE_POINT))
            throw std::runtime_error("Invalid private WBC state directory");
    }
    const int count=WideCharToMultiByte(CP_UTF8,WC_ERR_INVALID_CHARS,path.data(),int(path.size()),nullptr,0,nullptr,nullptr);
    if (!count) throw std::runtime_error("Cannot encode private WBC state directory");
    std::string utf8(size_t(count),'\0');
    if (WideCharToMultiByte(CP_UTF8,WC_ERR_INVALID_CHARS,path.data(),int(path.size()),utf8.data(),count,nullptr,nullptr)!=count)
        throw std::runtime_error("Cannot encode private WBC state directory");
    return utf8;
}

static bool beSignedOnline=true;
'@
}
if ($Sprites) { Add-Content -LiteralPath $Unit -Encoding utf8NoBOM -Value '#define BE_PROJECT_SPRITES 1' }
if ($Game) {
    Add-Content -LiteralPath $Unit -Encoding utf8NoBOM -Value @'
#define BE_PROJECT_GAME 1
static void* BEGameCreate() {
#ifdef BE_PROJECT_SPRITES
    auto game=std::make_unique<BeGameOwner>(true,beFrameOwners()>1);
#else
    auto game=std::make_unique<BeGameOwner>(false,beFrameOwners()>1);
#endif
#ifdef BE_SIGNED_CODE
    const auto directory=beSignedDirectory();
    const WangProtectedUpdateConfig trust{sizeof(WangProtectedUpdateConfig),0,beSignedMinimumEpoch,
         beSignedPublisher,sizeof(beSignedPublisher),beSignedApplication,sizeof(beSignedApplication)-1,
         beSignedChannel,sizeof(beSignedChannel)-1,directory.data(),directory.size()};
    beLoadResource(*game,313,&trust);
    if (beSignedOnline) game->startOffers(beDownloadSignedWbc);
#else
    beLoadResource(*game,313);
#endif
    return game.release();
}
static void BEGameDestroy(void* game) { delete static_cast<BeGameOwner*>(game); }
static int32_t BEGameSpeed(void* game,int32_t speed) {
    try { return game && static_cast<BeGameOwner*>(game)->speed(speed); }
    catch (...) { return 0; }
}
static int32_t BEGameFrame(void* game,int32_t ticks,int32_t buttons,float* out68) {
    try { return game && static_cast<BeGameOwner*>(game)->frame(ticks,buttons,out68); }
    catch (...) { return 0; }
}
'@
}
if ($Sprites) {
    Add-Content -LiteralPath $Unit -Encoding utf8NoBOM -Value @'
static int32_t BEGameSprites(void* game,int32_t width,int32_t height,float* out8192) {
    try { return game ? static_cast<BeGameOwner*>(game)->sprites(width,height,out8192) : -1; }
    catch (...) { return -1; }
}
'@
}
