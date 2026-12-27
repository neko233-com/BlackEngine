#requires -Version 7.7
# Emit the platform-neutral Wang Embed boundary for the temporary Win32 host.
param([Parameter(Mandatory)][string]$Unit,[switch]$Game,[switch]$Sprites,[switch]$CoreOnly)
$ErrorActionPreference='Stop'
if ($Sprites -and !$Game) { throw 'The sprite profile requires gameplay WBC' }
$source=@'
#include "WangEmbed.h"
#include <algorithm>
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
    uint64_t start(const char* name) {
        const auto value=call(name);
        const auto result=wang_embed_result_handle(engine);
        if (!result || (value.kind!=WANG_KIND_OBJ && value.kind!=WANG_KIND_HANDLE))
            throw std::runtime_error("Wang WBC session handle unavailable");
        return result;
    }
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

struct BeEmbeddedGame {
    BeEmbed embed;
    uint64_t session=0;
    int64_t frameApi=0;
    const char* frameField;
    float batch[8192]{};
    bool hasLight=true;
    int64_t indirect=0;
    explicit BeEmbeddedGame(bool sprites) : frameField(sprites ? "info" : "poses") {}
    void load(const uint8_t* bytes,size_t size) {
        embed.load(bytes,size);
        frameApi=embed.callInt("project_frame_api");
        if (frameApi!=1 && frameApi!=2) throw std::runtime_error("Unsupported Wang gameplay frame ABI");
        session=embed.start("project_create");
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

class BeGameOwner {
    BeOwner lane;
    std::unique_ptr<BeEmbeddedGame> game;
public:
    float indirect=0;
    BeGameOwner(bool sprites,bool separate) : lane(separate) {
        lane.sync([&]{ game=std::make_unique<BeEmbeddedGame>(sprites); });
    }
    ~BeGameOwner() { lane.sync([this]{ game.reset(); }); }
    void load(const uint8_t* bytes,size_t count) { lane.sync([&]{ game->load(bytes,count); }); }
    bool speed(int32_t value) {
        bool ok=false;
        lane.sync([&]{ ok=game->speed(value); });
        return ok;
    }
    bool frame(int32_t ticks,int32_t keys,float* out) {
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

template<class Runtime> static void beLoadResource(Runtime& runtime,WORD id) {
    auto resource=FindResourceW(nullptr,MAKEINTRESOURCEW(id),MAKEINTRESOURCEW(10));
    auto handle=resource ? LoadResource(nullptr,resource) : nullptr;
    const uint8_t* data=handle ? static_cast<const uint8_t*>(LockResource(handle)) : nullptr;
    if (!data) throw std::runtime_error("Missing packaged Wang WBC resource");
    runtime.load(data,SizeofResource(nullptr,resource));
}
'@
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
    beLoadResource(*game,313);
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
