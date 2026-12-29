// The exported session owns gameplay.Session. Every retained child has
// independent lifetime, including the cached sprite and avatar fast paths.
static uint64_t RetainGameField(BeGame* game,const char* key) {
    uint64_t state=0,value=0;
    if(wang_embed_value_retain_key(game->engine,game->session,"game",4,&state)!=WANG_OK || !state)return 0;
    const auto rc=wang_embed_value_retain_key(game->engine,state,key,std::strlen(key),&value);
    wang_embed_value_release(game->engine,state);
    return rc==WANG_OK ? value : 0;
}

extern "C" JNIEXPORT jint JNICALL
Java_com_blackengine_player_Live2DView_evaluate(JNIEnv *env,jclass,jlong handle,jbyteArray setup,jint ticks,jobject values){
    auto *g=reinterpret_cast<BeGame*>(handle);
    if(!g||!values||ticks<0||ticks>8||env->GetDirectBufferCapacity(values)<32768*4)return -1;
    auto *out=(float*)env->GetDirectBufferAddress(values);if(!out)return -1;
    if(!setup){
        const uint64_t actor=RetainGameField(g,"avatar");
        if(!actor)return -1;
        uint64_t packet=0;size_t n=0;
        const auto rc=wang_embed_value_retain_key(g->engine,actor,"packet",6,&packet);
        wang_embed_value_release(g->engine,actor);
        if(rc!=WANG_OK||!packet||!ReadArray(g->engine,out,32768,&n,packet))return -1;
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
    if(rc!=WANG_OK||!ReadArray(g->engine,out,32768,&n))return -1;
    return (jint)n;
}
