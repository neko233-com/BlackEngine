#include "Live2DDraw.h"
#include <android/asset_manager_jni.h>

extern "C" JNIEXPORT jlong JNICALL
Java_com_blackengine_player_Live2DView_open(JNIEnv *env,jclass,jobject assets) {
    AAssetManager *mgr=AAssetManager_fromJava(env,assets);
    AAsset *a=mgr?AAssetManager_open(mgr,"live2d.belive",AASSET_MODE_BUFFER):nullptr;
    if(!a)return 0;
    const off64_t n=AAsset_getLength64(a);
    BEAvatar *actor=n>0&&n<=268440000 ? be_avatar_open((const uint8_t*)AAsset_getBuffer(a),size_t(n)) : nullptr;
    AAsset_close(a);return reinterpret_cast<jlong>(actor);
}
extern "C" JNIEXPORT void JNICALL
Java_com_blackengine_player_Live2DView_close(JNIEnv*,jclass,jlong handle,jboolean active) {
    be_avatar_close(reinterpret_cast<BEAvatar*>(handle),active==JNI_TRUE);
}
extern "C" JNIEXPORT jboolean JNICALL
Java_com_blackengine_player_Live2DView_draw(JNIEnv *env,jclass,jlong handle,jint w,jint h,jobject values,jint n){
    if(!handle||!values||n<6||n>8192||env->GetDirectBufferCapacity(values)<n*4)return JNI_FALSE;
    return be_avatar_draw(reinterpret_cast<BEAvatar*>(handle),w,h,(float*)env->GetDirectBufferAddress(values),n)?JNI_TRUE:JNI_FALSE;
}
extern "C" JNIEXPORT jint JNICALL
Java_com_blackengine_player_Live2DView_evaluate(JNIEnv *env,jclass,jlong handle,jbyteArray setup,jint ticks,jobject values){
    auto *g=reinterpret_cast<BeGame*>(handle);
    if(!g||!values||ticks<0||ticks>8||env->GetDirectBufferCapacity(values)<8192*4)return -1;
    auto *out=(float*)env->GetDirectBufferAddress(values);if(!out)return -1;
    if(!setup){
        uint64_t actor=0,packet=0;size_t n=0;
        if(wang_embed_value_retain_key(g->engine,g->session,"avatar",6,&actor)!=WANG_OK||!actor)return -1;
        const auto rc=wang_embed_value_retain_key(g->engine,actor,"packet",6,&packet);
        wang_embed_value_release(g->engine,actor);
        if(rc!=WANG_OK||!packet||!ReadArray(g->engine,out,8192,&n,packet))return -1;
        return (jint)n;
    }
    WangValue args[3]={HandleValue(g->session),{},IntValue(ticks)},result{};
    jbyte *raw=setup?env->GetByteArrayElements(setup,nullptr):nullptr;
    if(setup&&!raw)return -1;
    args[1].kind=WANG_KIND_STR;
    args[1].s=raw?reinterpret_cast<const char*>(raw):"";
    args[1].s_len=setup?env->GetArrayLength(setup):0;
    const int rc=Call(g->engine,nullptr,"project_live2d",args,3,&result);
    if(raw)env->ReleaseByteArrayElements(setup,raw,JNI_ABORT);
    size_t n=0;
    if(rc!=WANG_OK||!ReadArray(g->engine,out,8192,&n))return -1;
    return (jint)n;
}
