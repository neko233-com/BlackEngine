// Platform glue for the optional dedicated GLES 3 surface. Animation, game
// input and fixed ticks are owned by the Wang session, never by this thread.
#include "Live2DDraw.h"
#include <stdlib.h>
#include <math.h>
#include <string.h>
#ifdef __ANDROID__
#include <GLES3/gl3.h>
#else
#define GLES_SILENCE_DEPRECATION 1
#include <OpenGLES/ES3/gl.h>
#endif
#define PURISM_CORE_IMPLEMENTATION
#include "PurismCoreBundle.h"

typedef struct { GLuint vao, position, uv, index; } AvatarMesh;
struct BEAvatar {
    void *mocMemory, *modelMemory;
    csmModel *model;
    int n, params, parts, sheets, w, h;
    csmVector2 size, origin;
    float ppu;
    AvatarMesh *meshes;
    int *order;
    GLuint program, mask, target, textures[256];
    GLint transform, offset, options, mult, screen;
};

static const char *vertex =
    "#version 300 es\n"
    "layout(location=0) in vec2 pos; layout(location=1) in vec2 uv;"
    "uniform mat2 transform; uniform vec2 offset; out vec2 st;"
    "void main(){gl_Position=vec4(transform*pos+offset,0.,1.); st=vec2(uv.x,1.-uv.y);}";
static const char *fragment =
    "#version 300 es\nprecision highp float; in vec2 st; out vec4 rgba;"
    "uniform sampler2D atlas,clipMap; uniform vec4 options,mult,screen;"
    "void main(){vec4 c=texture(atlas,st);c.rgb*=mult.rgb;c.rgb+=screen.rgb*(1.-c.rgb);"
    "float a=c.a*options.x;if(options.y!=0.){float m=texture(clipMap,gl_FragCoord.xy*options.zw).a;"
    "a*=options.y>0.?m:1.-m;}rgba=vec4(c.rgb*a,a);}";

static GLuint shader(GLenum kind,const char *src) {
    GLuint id=glCreateShader(kind); GLint ok=0;
    glShaderSource(id,1,&src,NULL);glCompileShader(id);glGetShaderiv(id,GL_COMPILE_STATUS,&ok);
    if(!ok){glDeleteShader(id);return 0;}return id;
}
static void sheet(GLuint id,int w,int h,const uint8_t *p) {
    glBindTexture(GL_TEXTURE_2D,id);
    glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MIN_FILTER,p?GL_LINEAR_MIPMAP_LINEAR:GL_LINEAR);
    glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MAG_FILTER,GL_LINEAR);
    glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_WRAP_S,GL_CLAMP_TO_EDGE);
    glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_WRAP_T,GL_CLAMP_TO_EDGE);
    glTexImage2D(GL_TEXTURE_2D,0,GL_RGBA8,w,h,0,GL_RGBA,GL_UNSIGNED_BYTE,p);
    if(p)glGenerateMipmap(GL_TEXTURE_2D);
}
void be_avatar_close(BEAvatar *a,int deleteGpu) {
    if(!a)return;
    if(deleteGpu){
        if(a->meshes) for(int i=0;i<a->n;i++){
            AvatarMesh *m=a->meshes+i;
            glDeleteVertexArrays(1,&m->vao);glDeleteBuffers(1,&m->position);
            glDeleteBuffers(1,&m->uv);glDeleteBuffers(1,&m->index);
        }
        glDeleteTextures(a->sheets,a->textures);glDeleteTextures(1,&a->mask);
        glDeleteFramebuffers(1,&a->target);glDeleteProgram(a->program);
    }
    free(a->mocMemory);free(a->modelMemory);free(a->meshes);free(a->order);free(a);
}
static uint32_t word(const uint8_t *p){uint32_t v;memcpy(&v,p,4);return v;}
BEAvatar *be_avatar_open(const uint8_t *p,size_t len) {
    if(!p||len<20||memcmp(p,"BLD1",4))return NULL;
    const uint32_t count=word(p+4),size=word(p+8),values=word(p+12);
    if(!count||count>256||size<704||size>134217728||size>len-16||values>8192)return NULL;
    BEAvatar *a=calloc(1,sizeof(*a));if(!a)return NULL;
    if(posix_memalign(&a->mocMemory,64,size))goto fail;
    memcpy(a->mocMemory,p+16,size);p+=16+size;len-=16+size;
    if(!csmHasMocConsistency(a->mocMemory,size))goto fail;
    csmMoc *moc=csmReviveMocInPlace(a->mocMemory,size);if(!moc)goto fail;
    const unsigned bytes=csmGetSizeofModel(moc);
    if(!bytes||bytes>268435456||posix_memalign(&a->modelMemory,16,bytes))goto fail;
    a->model=csmInitializeModelInPlace(moc,a->modelMemory,bytes);
    if(!a->model||csmGetOffscreenCount(a->model))goto fail;
    csmModel *model=a->model;
    a->params=csmGetParameterCount(model);a->parts=csmGetPartCount(model);
    a->n=csmGetDrawableCount(model);a->sheets=(int)count;
    if(a->n<=0||a->n>8192||a->params<0||a->parts<0||a->params>8192||a->parts>8192||6+a->params+a->parts!=(int)values)goto fail;
    csmReadCanvasInfo(model,&a->size,&a->origin,&a->ppu);
    if(!(a->size.X>0&&a->size.Y>0&&a->ppu>0))goto fail;
    GLuint vs=shader(GL_VERTEX_SHADER,vertex),fs=shader(GL_FRAGMENT_SHADER,fragment);
    if(!vs||!fs){glDeleteShader(vs);glDeleteShader(fs);goto fail;}
    a->program=glCreateProgram();glAttachShader(a->program,vs);glAttachShader(a->program,fs);
    glLinkProgram(a->program);glDeleteShader(vs);glDeleteShader(fs);
    GLint linked=0;glGetProgramiv(a->program,GL_LINK_STATUS,&linked);if(!linked)goto fail;
    glUseProgram(a->program);
    glUniform1i(glGetUniformLocation(a->program,"atlas"),0);
    glUniform1i(glGetUniformLocation(a->program,"clipMap"),1);
    a->transform=glGetUniformLocation(a->program,"transform");a->offset=glGetUniformLocation(a->program,"offset");
    a->options=glGetUniformLocation(a->program,"options");a->mult=glGetUniformLocation(a->program,"mult");a->screen=glGetUniformLocation(a->program,"screen");
    glActiveTexture(GL_TEXTURE0);glGenTextures(a->sheets,a->textures);
    size_t remaining=33554432;
    for(int i=0;i<a->sheets;i++){
        if(len<8)goto fail;
        unsigned w=word(p),h=word(p+4);p+=8;len-=8;
        if(!w||!h||w>4096||h>4096||w*h>remaining||4*w*h>len)goto fail;
        sheet(a->textures[i],w,h,p);remaining-=w*h;p+=4*w*h;len-=4*w*h;
    }
    if(len)goto fail;
    glGenTextures(1,&a->mask);glGenFramebuffers(1,&a->target);
    a->meshes=calloc(a->n,sizeof(AvatarMesh));a->order=calloc(a->n,sizeof(int));
    if(!a->meshes||!a->order)goto fail;
    for(int i=0;i<a->n;i++){
        const int n=csmGetDrawableVertexCounts(model)[i],length=csmGetDrawableIndexCounts(model)[i];
        const int ti=csmGetDrawableTextureIndices(model)[i],mc=csmGetDrawableMaskCounts(model)[i];
        if(n<0||n>65536||length<0||length%3||ti<0||ti>=a->sheets||mc<0||mc>a->n||csmGetDrawableBlendModes(model)[i]>2)goto fail;
        for(int k=0;k<mc;k++){int j=csmGetDrawableMasks(model)[i][k];if(j<0||j>=a->n||j==i)goto fail;}
        for(int k=0;k<length;k++)if(csmGetDrawableIndices(model)[i][k]>=n)goto fail;
        AvatarMesh *m=a->meshes+i;
        glGenVertexArrays(1,&m->vao);glBindVertexArray(m->vao);
        glGenBuffers(1,&m->position);glBindBuffer(GL_ARRAY_BUFFER,m->position);
        glBufferData(GL_ARRAY_BUFFER,n*8,NULL,GL_DYNAMIC_DRAW);glVertexAttribPointer(0,2,GL_FLOAT,GL_FALSE,0,NULL);glEnableVertexAttribArray(0);
        glGenBuffers(1,&m->uv);glBindBuffer(GL_ARRAY_BUFFER,m->uv);
        glBufferData(GL_ARRAY_BUFFER,n*8,csmGetDrawableVertexUvs(model)[i],GL_STATIC_DRAW);
        glVertexAttribPointer(1,2,GL_FLOAT,GL_FALSE,0,NULL);glEnableVertexAttribArray(1);
        glGenBuffers(1,&m->index);glBindBuffer(GL_ELEMENT_ARRAY_BUFFER,m->index);
        glBufferData(GL_ELEMENT_ARRAY_BUFFER,length*2,csmGetDrawableIndices(model)[i],GL_STATIC_DRAW);
    }
    glBindVertexArray(0);
    if(glGetError()!=GL_NO_ERROR)goto fail;
    return a;
fail:
    be_avatar_close(a,1);return NULL;
}
static void part(BEAvatar *a,int i,float alpha,float clip,int mask){
    csmModel *model=a->model;
    const int flags=csmGetDrawableConstantFlags(model)[i];
    glBindTexture(GL_TEXTURE_2D,a->textures[csmGetDrawableTextureIndices(model)[i]]);
    glBindVertexArray(a->meshes[i].vao);
    glUniform4fv(a->mult,1,(const GLfloat*)(csmGetDrawableMultiplyColors(model)+i));
    glUniform4fv(a->screen,1,(const GLfloat*)(csmGetDrawableScreenColors(model)+i));
    glUniform4f(a->options,alpha,clip,1.0f/a->w,1.0f/a->h);
    if(!mask&&(flags&1))glBlendFuncSeparate(GL_ONE,GL_ONE,GL_ZERO,GL_ONE);
    else if(!mask&&(flags&2))glBlendFuncSeparate(GL_DST_COLOR,GL_ONE_MINUS_SRC_ALPHA,GL_ZERO,GL_ONE);
    else glBlendFunc(GL_ONE,GL_ONE_MINUS_SRC_ALPHA);
    glDrawElements(GL_TRIANGLES,csmGetDrawableIndexCounts(model)[i],GL_UNSIGNED_SHORT,NULL);
}
int be_avatar_draw(BEAvatar *a,int w,int h,const float *v,int count){
    if(!a||!v||count!=6+a->params+a->parts||w<1||h<1||w>8192||h>8192)return 0;
    for(int i=0;i<count;i++)if(!isfinite(v[i]))return 0;
    GLint target=0;glGetIntegerv(GL_FRAMEBUFFER_BINDING,&target);
    glViewport(0,0,w,h);glDisable(GL_DEPTH_TEST);glDisable(GL_CULL_FACE);glDisable(GL_SCISSOR_TEST);
    glClearColor(0,0,0,0);glClear(GL_COLOR_BUFFER_BIT);
    if(v[0]==0||v[4]<=0)return 1;
    csmModel *m=a->model;
    memcpy(csmGetParameterValues(m),v+6,a->params*sizeof(float));
    if(a->parts)memcpy(csmGetPartOpacities(m),v+6+a->params,a->parts*sizeof(float));
    csmResetDrawableDynamicFlags(m);csmUpdateModel(m);
    if(csmGetLastError(m))return 0;
    glUseProgram(a->program);glEnable(GL_BLEND);
    glActiveTexture(GL_TEXTURE1);
    if(w!=a->w||h!=a->h){
        a->w=w;a->h=h;sheet(a->mask,w,h,NULL);
        glBindFramebuffer(GL_FRAMEBUFFER,a->target);
        glFramebufferTexture2D(GL_FRAMEBUFFER,GL_COLOR_ATTACHMENT0,GL_TEXTURE_2D,a->mask,0);
        GLenum status=glCheckFramebufferStatus(GL_FRAMEBUFFER);
        glBindFramebuffer(GL_FRAMEBUFFER,(GLuint)target);
        if(status!=GL_FRAMEBUFFER_COMPLETE)return 0;
    }
    glBindTexture(GL_TEXTURE_2D,a->mask);glActiveTexture(GL_TEXTURE0);
    const float scale=2*v[3]*fminf(w/a->size.X,h/a->size.Y),cs=cosf(v[5]),sn=sinf(v[5]);
    const float sx=scale*a->ppu/w,sy=scale*a->ppu/h;
    const float matrix[]={sx*cs,sy*sn,-sx*sn,sy*cs};
    glUniformMatrix2fv(a->transform,1,GL_FALSE,matrix);
    glUniform2f(a->offset,2*v[1]-1+scale*(a->origin.X-a->size.X/2)/w,1-2*v[2]+scale*(a->size.Y/2-a->origin.Y)/h);
    const int *order=csmGetRenderOrders(m);
    memset(a->order,0xff,a->n*sizeof(int));
    for(int i=0;i<a->n;i++){
        int pos=order[i];if(pos<0||pos>=a->n||a->order[pos]!=-1)return 0;
        a->order[pos]=i;
        glBindBuffer(GL_ARRAY_BUFFER,a->meshes[i].position);
        glBufferSubData(GL_ARRAY_BUFFER,0,csmGetDrawableVertexCounts(m)[i]*8,csmGetDrawableVertexPositions(m)[i]);
    }
    for(int k=0;k<a->n;k++){
        const int i=a->order[k],n=csmGetDrawableMaskCounts(m)[i];
        float opacity=csmGetDrawableOpacities(m)[i]*v[4];
        if(!(csmGetDrawableDynamicFlags(m)[i]&1)||opacity<=0)continue;
        float clip=0;
        if(n){
            glActiveTexture(GL_TEXTURE1);glBindTexture(GL_TEXTURE_2D,a->textures[0]);glActiveTexture(GL_TEXTURE0);
            glBindFramebuffer(GL_FRAMEBUFFER,a->target);glClear(GL_COLOR_BUFFER_BIT);
            for(int j=0;j<n;j++)part(a,csmGetDrawableMasks(m)[i][j],1,0,1);
            glBindFramebuffer(GL_FRAMEBUFFER,(GLuint)target);
            glActiveTexture(GL_TEXTURE1);glBindTexture(GL_TEXTURE_2D,a->mask);glActiveTexture(GL_TEXTURE0);
            clip=(csmGetDrawableConstantFlags(m)[i]&8)?-1:1;
        }
        part(a,i,opacity,clip,0);
    }
    glBindVertexArray(0);return glGetError()==GL_NO_ERROR;
}
