#requires -Version 7.5
# Emit the JNI boundary between the Android Vulkan player and the Wang Embed C ABI.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$OutFile, [bool]$Particles=$true)
$ErrorActionPreference='Stop'
$source=@'
#include <jni.h>
#include <android/log.h>
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <new>
#include "WangEmbed.h"

struct BeGame { WangEngine* engine=nullptr; uint64_t session=0; bool sprites=false; int32_t frameApi=0; int64_t speed=1; };
#if BE_PARTICLES
struct BeParticleItem { float values[8]; float depth; unsigned order; };
struct BeParticleStream { BeParticleItem items[4096]; };
static_assert(sizeof(BeParticleStream)==4096*40);
struct BeParticles {
    BeGame* game=nullptr;
    uint64_t world=0;
    int32_t settings[10]{};
    int64_t tick=0;
    double previousFrame=0;
};
#endif

static void Fail(JNIEnv* env,const char* message) {
    jclass type=env->FindClass("java/lang/IllegalStateException");
    if(type) env->ThrowNew(type,message);
}
static void EmbedError(void*,const WangError* error) {
    if(!error) return;
    const int moduleLength=static_cast<int>((std::min)(error->module_len,size_t(512)));
    const int pathLength=static_cast<int>((std::min)(error->path_len,size_t(1024)));
    const int messageLength=static_cast<int>((std::min)(error->message_len,size_t(4096)));
    __android_log_print(ANDROID_LOG_ERROR,"BlackEngine","Wang Embed error code=%d module=%.*s path=%.*s message=%.*s",
        error->code,moduleLength,error->module ? error->module : "",pathLength,error->path ? error->path : "",
        messageLength,error->message ? error->message : "");
}
static WangValue IntValue(int64_t value) { WangValue out{};out.kind=WANG_KIND_INT;out.i=value;return out; }
static WangValue HandleValue(uint64_t value) { WangValue out{};out.kind=WANG_KIND_HANDLE;out.u=value;return out; }
static int32_t Call(WangEngine* engine,const char* module,const char* function,
                    const WangValue* args,size_t count,WangValue* out) {
    return wang_embed_call(engine,module,module ? std::strlen(module) : 0,
        function,std::strlen(function),args,count,out);
}
static bool ReadArray(WangEngine* engine,float* output,size_t capacity,size_t* count) {
    const uint64_t handle=wang_embed_result_handle(engine);
    if(!handle) return false;
    size_t length=0;
    if(wang_embed_value_len(engine,handle,&length)!=WANG_OK || length>capacity) {
        wang_embed_value_release(engine,handle);return false;
    }
    for(size_t i=0;i<length;i++) {
        WangValue value{};
        if(wang_embed_value_get_index(engine,handle,i,&value)!=WANG_OK) {
            wang_embed_value_release(engine,handle);return false;
        }
        if(value.kind==WANG_KIND_FLOAT) output[i]=static_cast<float>(value.f);
        else if(value.kind==WANG_KIND_INT) output[i]=static_cast<float>(value.i);
        else if(value.kind==WANG_KIND_UINT) output[i]=static_cast<float>(value.u);
        else { wang_embed_value_release(engine,handle);return false; }
        if(!std::isfinite(output[i])) { wang_embed_value_release(engine,handle);return false; }
    }
    wang_embed_value_release(engine,handle);
    *count=length;
    return true;
}
#if BE_PARTICLES
static bool ReadEmitterDefaults(BeGame* game,int32_t* settings) {
    WangValue result{};
    if(Call(game->engine,"src/BePlayerVfx.wang","project_vfx_defaults",nullptr,0,&result)!=WANG_OK) return false;
    const uint64_t handle=wang_embed_result_handle(game->engine);
    if(!handle) return false;
    size_t count=0;
    if(wang_embed_value_len(game->engine,handle,&count)!=WANG_OK || count!=10){wang_embed_value_release(game->engine,handle);return false;}
    for(size_t i=0;i<10;i++){
        WangValue value{};
        if(wang_embed_value_get_index(game->engine,handle,i,&value)!=WANG_OK || value.kind!=WANG_KIND_INT ||
           value.i<INT32_MIN || value.i>INT32_MAX){wang_embed_value_release(game->engine,handle);return false;}
        settings[i]=static_cast<int32_t>(value.i);
    }
    wang_embed_value_release(game->engine,handle);
    return true;
}
static uint64_t CreateEmitter(BeGame* game,const int32_t* settings) {
    WangValue args[9];
    for(size_t i=0;i<9;i++) args[i]=IntValue(settings[i+1]);
    WangValue result{};
    if(Call(game->engine,"src/BePlayerVfx.wang","project_vfx_create",args,9,&result)!=WANG_OK) return 0;
    return wang_embed_result_handle(game->engine);
}
#endif
static bool CreateGame(JNIEnv* env,jbyteArray bytecode,jboolean sprites,BeGame** output) {
    if(!bytecode) return false;
    const jsize length=env->GetArrayLength(bytecode);
    if(length<=0 || length>16*1024*1024) return false;
    jbyte* bytes=env->GetByteArrayElements(bytecode,nullptr);
    if(!bytes) return false;
    WangConfig config{};
    config.allow_ffi=0;
    config.allow_native_pointer=0;
    config.single_thread=1;
    config.error_cb=EmbedError;
    WangEngine* engine=nullptr;
    if(wang_embed_abi_version()!=WANG_EMBED_ABI_VERSION) {
        __android_log_print(ANDROID_LOG_ERROR,"BlackEngine","Wang Embed ABI mismatch: expected=%u actual=%u",WANG_EMBED_ABI_VERSION,wang_embed_abi_version());
        env->ReleaseByteArrayElements(bytecode,bytes,JNI_ABORT);return false;
    }
    const int32_t initStatus=wang_embed_init(&config,&engine);
    if(initStatus!=WANG_OK || !engine) {
        __android_log_print(ANDROID_LOG_ERROR,"BlackEngine","wang_embed_init failed status=%d",initStatus);
        env->ReleaseByteArrayElements(bytecode,bytes,JNI_ABORT);return false;
    }
    const int32_t loaded=wang_embed_load_bytecode(engine,reinterpret_cast<const uint8_t*>(bytes),static_cast<size_t>(length));
    env->ReleaseByteArrayElements(bytecode,bytes,JNI_ABORT);
    if(loaded!=WANG_OK) { __android_log_print(ANDROID_LOG_ERROR,"BlackEngine","wang_embed_load_bytecode failed status=%d",loaded);wang_embed_shutdown(engine);return false; }
    WangValue frameApi{};
    const int32_t apiStatus=Call(engine,nullptr,"project_frame_api",nullptr,0,&frameApi);
    if(apiStatus!=WANG_OK || frameApi.kind!=WANG_KIND_INT || (frameApi.i!=1 && frameApi.i!=2)) {
        __android_log_print(ANDROID_LOG_ERROR,"BlackEngine","project_frame_api failed status=%d kind=%d value=%lld",apiStatus,frameApi.kind,static_cast<long long>(frameApi.i));
        wang_embed_shutdown(engine);return false;
    }
    WangValue started{};
    const int32_t startStatus=Call(engine,nullptr,"project_create",nullptr,0,&started);
    if(startStatus!=WANG_OK) { __android_log_print(ANDROID_LOG_ERROR,"BlackEngine","project_create failed status=%d",startStatus);wang_embed_shutdown(engine);return false; }
    const uint64_t session=wang_embed_result_handle(engine);
    if(!session) { __android_log_print(ANDROID_LOG_ERROR,"BlackEngine","project_create returned no session handle");wang_embed_shutdown(engine);return false; }
    BeGame* game=new(std::nothrow) BeGame();
    if(!game) { wang_embed_shutdown(engine);return false; }
    game->engine=engine;game->session=session;game->sprites=sprites==JNI_TRUE;game->frameApi=static_cast<int32_t>(frameApi.i);
    WangValue speedArgs[2]={HandleValue(session),IntValue(0)},speedResult{};
    if(Call(engine,nullptr,"project_speed",speedArgs,2,&speedResult)!=WANG_OK || speedResult.kind!=WANG_KIND_INT ||
       speedResult.i<1 || speedResult.i>4){
        __android_log_print(ANDROID_LOG_ERROR,"BlackEngine","project_speed failed while reading baked speed");
        wang_embed_shutdown(engine);delete game;return false;
    }
    game->speed=speedResult.i;
    *output=game;
    return true;
}

extern "C" JNIEXPORT jint JNICALL
Java_com_blackengine_player_PlayerGame_indirect(JNIEnv* env,jclass,jlong raw) {
    auto* g=reinterpret_cast<BeGame*>(raw);
    WangValue result{},arg=HandleValue(g ? g->session : 0);
    if(!g || Call(g->engine,nullptr,"project_light",&arg,1,&result)!=WANG_OK ||
       result.kind!=WANG_KIND_INT || result.i<0 || result.i>0xffffff) {
        Fail(env,"Invalid Wang indirect light");return 0;
    }
    return jint(result.i);
}
extern "C" JNIEXPORT jfloat JNICALL
Java_com_blackengine_player_PlayerGame_angle(JNIEnv* env,jclass,jlong raw,jlong elapsed) {
    auto* g=reinterpret_cast<BeGame*>(raw);
    WangValue result{},arg=IntValue(elapsed);
    if(!g || Call(g->engine,nullptr,"Yaw",&arg,1,&result)!=WANG_OK || result.kind!=WANG_KIND_FLOAT) {
        Fail(env,"Invalid Wang presentation clock");return 0;
    }
    return jfloat(result.f);
}
extern "C" JNIEXPORT jlong JNICALL
Java_com_blackengine_player_PlayerGame_transition(JNIEnv* env,jclass,jlong raw,jlong cursor,jlong ticks,
    jlong event,jlong after,jlong next,jlong primary,jlong secondary,jlong speed) {
    auto* g=reinterpret_cast<BeGame*>(raw);
    WangValue args[]={IntValue(cursor),IntValue(ticks),IntValue(event),IntValue(after),
                      IntValue(next),IntValue(primary),IntValue(secondary),IntValue(speed)}, result{};
    if(!g || Call(g->engine,nullptr,"Step",args,8,&result)!=WANG_OK || result.kind!=WANG_KIND_INT) {
        Fail(env,"Invalid Wang behavior step");return -1;
    }
    return result.i;
}
extern "C" JNIEXPORT jlong JNICALL
Java_com_blackengine_player_PlayerGame_create(JNIEnv* env,jclass,jbyteArray bytecode,jboolean sprites) {
    BeGame* game=nullptr;
    if(!CreateGame(env,bytecode,sprites,&game)) { Fail(env,"Wang Embed could not load gameplay.wanglib");return 0; }
    return reinterpret_cast<jlong>(game);
}
extern "C" JNIEXPORT jboolean JNICALL
Java_com_blackengine_player_PlayerGame_setSpeed(JNIEnv*,jclass,jlong raw,jint speed) {
    auto* game=reinterpret_cast<BeGame*>(raw);
    if(!game || speed<0 || speed>4) return JNI_FALSE;
    WangValue args[2]={HandleValue(game->session),IntValue(speed)},result{};
    if(Call(game->engine,nullptr,"project_speed",args,2,&result)!=WANG_OK || result.kind!=WANG_KIND_INT ||
       result.i<1 || result.i>4) return JNI_FALSE;
    game->speed=result.i;
    return JNI_TRUE;
}
extern "C" JNIEXPORT void JNICALL
Java_com_blackengine_player_PlayerGame_sample(JNIEnv* env,jclass,jlong raw,jint ticks,jint buttons,jfloatArray output) {
    auto* game=reinterpret_cast<BeGame*>(raw);
    if(!game || !output || env->GetArrayLength(output)!=68 || ticks<0 || ticks>8 || buttons<0 || buttons>255) {
        Fail(env,"Invalid Wang gameplay frame request");return;
    }
    WangValue args[3]={HandleValue(game->session),IntValue(ticks),IntValue(buttons)},result{};
    float poses[68]{};size_t count=0;
    if(Call(game->engine,nullptr,"project_frame",args,3,&result)!=WANG_OK ||
       !ReadArray(game->engine,poses,68,&count) || count!=68) {
        Fail(env,"Wang project_frame failed");return;
    }
    env->SetFloatArrayRegion(output,0,68,poses);
}
extern "C" JNIEXPORT jint JNICALL
Java_com_blackengine_player_PlayerGame_sprites(JNIEnv* env,jclass,jlong raw,jint width,jint height,jobject output) {
    auto* game=reinterpret_cast<BeGame*>(raw);
    if(!game || !output || width<=0 || height<=0 || env->GetDirectBufferCapacity(output)!=8192*sizeof(float)) return -1;
    auto* data=static_cast<float*>(env->GetDirectBufferAddress(output));if(!data) return -1;
    WangValue args[3]={HandleValue(game->session),IntValue(width),IntValue(height)},result{};
    size_t count=0;
    if(Call(game->engine,nullptr,"project_sprites",args,3,&result)!=WANG_OK || !ReadArray(game->engine,data,8192,&count) ||
       count==0 || count%8!=0 || count>8192) return -1;
    return static_cast<jint>(count/8);
}
extern "C" JNIEXPORT void JNICALL
Java_com_blackengine_player_PlayerGame_destroy(JNIEnv*,jclass,jlong raw) {
    auto* game=reinterpret_cast<BeGame*>(raw);if(!game) return;
    wang_embed_shutdown(game->engine);delete game;
}

#if BE_PARTICLES
extern "C" JNIEXPORT jint JNICALL
Java_com_blackengine_player_ParticleBatch_mode(JNIEnv* env,jclass,jlong raw) {
    auto* game=reinterpret_cast<BeGame*>(raw);if(!game) return -1;
    WangValue result{};if(Call(game->engine,"src/BePlayerVfx.wang","project_vfx_canvas",nullptr,0,&result)!=WANG_OK || result.kind!=WANG_KIND_INT) {
        Fail(env,"Wang project_vfx_canvas failed");return -1;
    }
    return static_cast<jint>(1+result.i);
}
extern "C" JNIEXPORT jlong JNICALL
Java_com_blackengine_player_ParticleBatch_create(JNIEnv* env,jclass,jlong raw) {
    auto* game=reinterpret_cast<BeGame*>(raw);if(!game) return 0;
    auto* fx=new(std::nothrow) BeParticles();if(!fx) return 0;
    fx->game=game;
    if(!ReadEmitterDefaults(game,fx->settings)){delete fx;Fail(env,"Wang project_vfx_defaults failed");return 0;}
    fx->world=CreateEmitter(game,fx->settings);
    if(!fx->world){delete fx;Fail(env,"Wang project_vfx_create failed");return 0;}
    return reinterpret_cast<jlong>(fx);
}
extern "C" JNIEXPORT jlong JNICALL
Java_com_blackengine_player_ParticleBatch_candidate(JNIEnv* env,jclass,jlong raw,jintArray settings) {
    auto* old=reinterpret_cast<BeParticles*>(raw);if(!old) return 0;
    int32_t values[10];
    if(settings){
        if(env->GetArrayLength(settings)!=10){Fail(env,"Invalid particle settings length");return 0;}
        env->GetIntArrayRegion(settings,0,10,values);if(env->ExceptionCheck()) return 0;
    }else if(!ReadEmitterDefaults(old->game,values)){Fail(env,"Wang project_vfx_defaults failed");return 0;}
    if(!settings && std::memcmp(values,old->settings,sizeof(values))==0) return raw;
    auto* next=new(std::nothrow) BeParticles();if(!next) return 0;
    next->game=old->game;std::memcpy(next->settings,values,sizeof(values));next->previousFrame=old->previousFrame;
    next->world=CreateEmitter(next->game,next->settings);
    if(!next->world){delete next;Fail(env,"Wang project_vfx_create candidate failed");return 0;}
    return reinterpret_cast<jlong>(next);
}
extern "C" JNIEXPORT jint JNICALL
Java_com_blackengine_player_ParticleBatch_space(JNIEnv*,jclass,jlong raw) {
    auto* fx=reinterpret_cast<BeParticles*>(raw);return fx ? (fx->settings[0] ? 1+fx->settings[1] : 0) : -1;
}
extern "C" JNIEXPORT void JNICALL
Java_com_blackengine_player_ParticleBatch_destroy(JNIEnv*,jclass,jlong raw) {
    auto* fx=reinterpret_cast<BeParticles*>(raw);if(!fx) return;
    if(fx->world) wang_embed_value_release(fx->game->engine,fx->world);delete fx;
}
extern "C" JNIEXPORT jboolean JNICALL
Java_com_blackengine_player_ParticleBatch_advance(JNIEnv* env,jclass,jlong raw,jint ticks,jint buttons,jint speed,jfloat frame) {
    auto* fx=reinterpret_cast<BeParticles*>(raw);
    if(!fx || ticks<0 || ticks>8 || buttons<0 || buttons>255 || speed<0 || speed>4 || !std::isfinite(frame)) return JNI_FALSE;
    if(!fx->settings[0] || ticks==0) return JNI_TRUE;
    if(buttons&128){uint64_t replacement=CreateEmitter(fx->game,fx->settings);if(!replacement) return JNI_FALSE;
        wang_embed_value_release(fx->game->engine,fx->world);fx->world=replacement;fx->tick=0;fx->previousFrame=frame;return JNI_TRUE;}
    int64_t count=ticks;int64_t velocity=speed;
    if(fx->game->sprites){
        if(frame<0 || std::floor(frame)!=frame) return JNI_FALSE;
        const double delta=double(frame)-fx->previousFrame;
        if(delta<0 || delta>ticks*4) return JNI_FALSE;
        count=static_cast<int64_t>(delta);velocity=1;fx->previousFrame=frame;
    }
    if(count==0) return JNI_TRUE;
    WangValue args[3]={HandleValue(fx->world),IntValue(count),IntValue(velocity)},result{};
    if(Call(fx->game->engine,"src/BePlayerVfx.wang","project_vfx_advance",args,3,&result)!=WANG_OK || result.kind!=WANG_KIND_INT || result.i<0) return JNI_FALSE;
    fx->tick=result.i;return JNI_TRUE;
}
extern "C" JNIEXPORT jint JNICALL
Java_com_blackengine_player_ParticleBatch_snapshot(JNIEnv* env,jclass,jlong raw,jobject output) {
    auto* fx=reinterpret_cast<BeParticles*>(raw);
    if(!fx || !output || env->GetDirectBufferCapacity(output)!=4096*7*sizeof(float)) return -1;
    auto* snapshot=static_cast<float*>(env->GetDirectBufferAddress(output));if(!snapshot) return -1;
    if(!fx->settings[0]) return 0;
    WangValue arg=HandleValue(fx->world),result{};size_t length=0;
    if(Call(fx->game->engine,"src/BePlayerVfx.wang","project_vfx_draw",&arg,1,&result)!=WANG_OK) return -1;
    const uint64_t handle=wang_embed_result_handle(fx->game->engine);
    if(!handle) return -1;
    if(wang_embed_value_len(fx->game->engine,handle,&length)!=WANG_OK || length%7 || length>4096*7){wang_embed_value_release(fx->game->engine,handle);return -1;}
    const unsigned entries=static_cast<unsigned>(length/7);
    for(unsigned i=0;i<entries;i++){
        float* a=snapshot+i*7;
        for(unsigned j=0;j<7;j++){WangValue v{};if(wang_embed_value_get_index(fx->game->engine,handle,i*7+j,&v)!=WANG_OK){wang_embed_value_release(fx->game->engine,handle);return -1;}
            if(v.kind==WANG_KIND_FLOAT)a[j]=float(v.f);else if(v.kind==WANG_KIND_INT)a[j]=float(v.i);else{wang_embed_value_release(fx->game->engine,handle);return -1;}
            if(!std::isfinite(a[j]) || std::abs(a[j])>1e10f){wang_embed_value_release(fx->game->engine,handle);return -1;}}
        if(a[0]!=float(fx->settings[1]) || a[4]<=0 || a[5]<0 || a[5]>16777215 || std::floor(a[5])!=a[5] || a[6]<0 || a[6]>1){wang_embed_value_release(fx->game->engine,handle);return -1;}
    }
    wang_embed_value_release(fx->game->engine,handle);
    return static_cast<jint>(entries);
}

// Pure presentation work. No Wang handle, engine, emitter or GL context
// crosses into the render owner. Compact the sorted records in place.
extern "C" JNIEXPORT jint JNICALL
Java_com_blackengine_player_ParticleBatch_draw(JNIEnv* env,jclass,jobject input,jint count,jboolean canvas,jfloatArray view,jint width,jint height,jfloat yaw,jobject output) {
    if(!input || count<0 || count>4096 || !view || env->GetArrayLength(view)!=16 || width<=0 || height<=0 || !std::isfinite(yaw) || !output ||
       env->GetDirectBufferCapacity(input)!=4096*7*sizeof(float) || env->GetDirectBufferCapacity(output)!=sizeof(BeParticleStream)) return -1;
    auto* snapshot=static_cast<const float*>(env->GetDirectBufferAddress(input));
    void* storage=env->GetDirectBufferAddress(output);
    if(!snapshot || !storage || reinterpret_cast<uintptr_t>(storage)%alignof(BeParticleStream)) return -1;
    auto* sorted=(new(storage) BeParticleStream)->items;
    const unsigned entries=static_cast<unsigned>(count);
    float camera[96]{};camera[21]=float(height)/width;camera[93]=(std::min)(1.f,float(width)/height);camera[94]=float(width);camera[95]=float(height);
    if(!canvas){env->GetFloatArrayRegion(view,0,16,camera);if(env->ExceptionCheck()) return -1;camera[24]=yaw;}
    const float sn=std::sin(camera[24]),cs=std::cos(camera[24]);
    const float fy=std::sqrt(camera[1]*camera[1]+camera[5]*camera[5]+camera[9]*camera[9]);const float fit=camera[93]>0?camera[93]:1.f;
    unsigned kept=0;
    for(unsigned i=0;i<entries;i++){
        const float* a=snapshot+i*7;
        auto& item=sorted[kept];float* p=item.values;
        if(canvas){p[0]=2*a[1]/camera[94];p[1]=-2*a[2]/camera[95];p[2]=0;p[3]=1;p[4]=(std::max)(1.f,a[4])/camera[94];p[5]=(std::max)(1.f,a[4])/camera[95];}
        else{float x=cs*a[1]+sn*a[3],z=cs*a[3]-sn*a[1];for(int k=0;k<4;k++)p[k]=camera[k]*x+camera[4+k]*a[2]+camera[8+k]*z+camera[12+k];
            if(p[3]<=0 || p[2]<-p[3] || p[2]>p[3]) continue;p[0]*=camera[21]*fit;p[1]*=fit;p[5]=(std::max)(p[3]/camera[95],a[4]*0.5f*fy*fit);p[4]=p[5]*camera[21];}
        if(std::abs(p[0])>p[3]+p[4] || std::abs(p[1])>p[3]+p[5]) continue;
        p[6]=a[5];p[7]=a[6];item.depth=p[2]/p[3];item.order=i;kept++;
    }
    if(!canvas)std::sort(sorted,sorted+kept,[](const BeParticleItem& a,const BeParticleItem& b){return a.depth==b.depth?a.order<b.order:a.depth>b.depth;});
    auto* packed=static_cast<unsigned char*>(storage);
    for(unsigned i=1;i<kept;i++)std::memmove(packed+i*8*sizeof(float),sorted[i].values,8*sizeof(float));
    return static_cast<jint>(kept);
}
extern "C" JNIEXPORT jlong JNICALL
Java_com_blackengine_player_ParticleBatch_tick(JNIEnv*,jclass,jlong raw){auto* fx=reinterpret_cast<BeParticles*>(raw);return fx?fx->tick:-1;}
extern "C" JNIEXPORT jlong JNICALL
Java_com_blackengine_player_ParticleBatch_hash(JNIEnv*,jclass,jlong raw){auto* fx=reinterpret_cast<BeParticles*>(raw);if(!fx)return -1;
    WangValue arg=HandleValue(fx->world),result{};if(Call(fx->game->engine,"src/BePlayerVfx.wang","project_vfx_hash",&arg,1,&result)!=WANG_OK || result.kind!=WANG_KIND_INT)return -1;return result.i;}
#endif
'@
$source = "#define BE_PARTICLES $([int]$Particles)`n" + $source
[void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($OutFile)))
[IO.File]::WriteAllText([IO.Path]::GetFullPath($OutFile),$source,[Text.UTF8Encoding]::new($false))
