// Shared native adapter. The Wang session owns the timeline and physics.
// Deform each instance, then submit its triangles inside the game render pass.
#include "Live2DDraw.h"
#include <stdlib.h>
#include <math.h>
#include <string.h>
#define PURISM_CORE_IMPLEMENTATION
#include "PurismCoreBundle.h"

typedef struct {
    void *moc,*storage;
    csmModel *model;
    int n,params,parts,base,*order;
    csmVector2 size,origin;
    float ppu;
} Model;
typedef struct {const uint8_t *data;int w,h;} Sheet;
typedef struct {float x,y,z;} Vec;
typedef struct {Vec o,x,y,z;} Transform;
typedef struct {float pos[4],uv[4],multiply[4],screen[4];} Vertex;
typedef struct {
    Model *asset;const float *values;
    int layer,cut,world,enabled;float depth;
    Transform basis;
} Instance;
struct BEStage {
    Model models[16];
    Sheet sheets[256];
    int count,sheetCount,drawCount,vertexCount,capacity,reference;
    BEDraw *commands;
    Vertex *vertices;
};
void be_stage_close(BEStage *s){
    if(!s)return;
    for(int i=0;i<16;i++){
        free(s->models[i].order);free(s->models[i].storage);free(s->models[i].moc);
    }
    free(s->vertices);free(s->commands);free(s);
}
int be_sheet_count(const BEStage *s){return s->sheetCount;}
const uint8_t *be_sheet(const BEStage *s,int i,int *w,int *h){
    if(i<0||i>=s->sheetCount)return NULL;
    *w=s->sheets[i].w;*h=s->sheets[i].h;return s->sheets[i].data;
}
static uint32_t word(const uint8_t *p){uint32_t v;memcpy(&v,p,4);return v;}
static int load(BEStage *s,Model *a,const uint8_t *p,size_t len){
    if(len<20||memcmp(p,"BLD1",4))return 0;
    uint32_t count=word(p+4),size=word(p+8),values=word(p+12);
    if(!count||count>256-s->sheetCount||size<704||size>134217728||size>len-16||values>8192)return 0;
    a->base=s->sheetCount;
    if(posix_memalign(&a->moc,64,size))return 0;
    memcpy(a->moc,p+16,size);p+=16+size;len-=16+size;
    if(!csmHasMocConsistency(a->moc,size))return 0;
    csmMoc *moc=csmReviveMocInPlace(a->moc,size);if(!moc)return 0;
    unsigned bytes=csmGetSizeofModel(moc);
    if(!bytes||bytes>268435456||posix_memalign(&a->storage,16,bytes))return 0;
    csmModel *m=a->model=csmInitializeModelInPlace(moc,a->storage,bytes);
    if(!m||csmGetOffscreenCount(m))return 0;
    a->params=csmGetParameterCount(m);a->parts=csmGetPartCount(m);a->n=csmGetDrawableCount(m);
    if(a->n<=0||a->n>8192||a->params<0||a->parts<0||a->params>8192||a->parts>8192||6+a->params+a->parts!=values)return 0;
    csmReadCanvasInfo(m,&a->size,&a->origin,&a->ppu);
    if(!(a->size.X>0&&a->size.Y>0&&a->ppu>0))return 0;
    for(unsigned i=0;i<count;i++){
        if(len<8)return 0;
        unsigned w=word(p),h=word(p+4);p+=8;len-=8;
        if(!w||!h||w>4096||h>4096||4*w*h>len)return 0;
        s->sheets[s->sheetCount++]=(Sheet){p,(int)w,(int)h};p+=4*w*h;len-=4*w*h;
    }
    a->order=malloc(a->n*sizeof(int));
    if(len||!a->order)return 0;
    for(int i=0;i<a->n;i++){
        int n=csmGetDrawableVertexCounts(m)[i],length=csmGetDrawableIndexCounts(m)[i];
        int ti=csmGetDrawableTextureIndices(m)[i],mc=csmGetDrawableMaskCounts(m)[i];
        if(n<0||n>65536||length<0||length%3||length>1048576||ti<0||ti>=count||mc<0||mc>a->n||csmGetDrawableBlendModes(m)[i]>2)return 0;
        for(int k=0;k<mc;k++){int j=csmGetDrawableMasks(m)[i][k];if(j<0||j>=a->n||j==i)return 0;}
        for(int k=0;k<length;k++)if(csmGetDrawableIndices(m)[i][k]>=n)return 0;
    }
    return 1;
}
BEStage *be_stage_open(const uint8_t *p,size_t len){
    if(!p||len<8||len>536870912)return NULL;
    BEStage *s=calloc(1,sizeof(*s));if(!s)return NULL;
    s->commands=calloc(16384,sizeof(BEDraw));if(!s->commands)goto fail;
    if(!memcmp(p,"BLD1",4)){
        s->count=1;
        if(load(s,s->models,p,len))return s;
        goto fail;
    }
    if(memcmp(p,"BLS1",4)||word(p+4)<1||word(p+4)>16)goto fail;
    s->count=(int)word(p+4);p+=8;len-=8;
    for(int i=0;i<s->count;i++){
        if(len<4)goto fail;
        size_t n=word(p);p+=4;len-=4;
        if(n>len||!load(s,s->models+i,p,n))goto fail;
        p+=n;len-=n;
    }
    if(!len)return s;
fail:
    be_stage_close(s);return NULL;
}
static Vec add(Vec a,Vec b){return (Vec){a.x+b.x,a.y+b.y,a.z+b.z};}
static Vec mul(Vec v,float k){return (Vec){v.x*k,v.y*k,v.z*k};}
static Vec linear(Transform t,Vec v){return add(add(mul(t.x,v.x),mul(t.y,v.y)),mul(t.z,v.z));}
static Transform compose(Transform t,Transform a){
    return (Transform){add(t.o,linear(t,a.o)),linear(t,a.x),linear(t,a.y),linear(t,a.z)};
}
static Transform local(const float *f,int world,float aspect){
    float a=f[12],b=f[13],c=f[14],x=cosf(a),y=sinf(a),u=cosf(b),v=sinf(b),r=cosf(c),s=sinf(c);
    Vec o={f[6],f[7],f[8]};
    if(!world){o.x*=aspect;o.y= -o.y;}
    return (Transform){o,mul((Vec){r*u,s*u,-v},f[9]),
        mul((Vec){r*v*y-s*x,s*v*y+r*x,u*y},f[10]),mul((Vec){r*v*x+s*y,s*v*x-r*y,u*x},f[11])};
}
static int part(BEStage *s,Instance *item,Transform t,int i,float opacity,int clip){
    Model *a=item->asset;csmModel *m=a->model;
    const int len=csmGetDrawableIndexCounts(m)[i];
    if(!len)return 1;
    if(len>1048576-s->vertexCount||s->drawCount>=16384)return 0;
    if(s->vertexCount+len>s->capacity){
        int cap=s->capacity?s->capacity:16384;
        while(cap<s->vertexCount+len)cap*=2;
        Vertex *p=realloc(s->vertices,sizeof(Vertex)*cap);if(!p)return 0;
        s->vertices=p;s->capacity=cap;
    }
    const int flags=csmGetDrawableConstantFlags(m)[i];
    const int sheet=a->base+csmGetDrawableTextureIndices(m)[i];
    s->commands[s->drawCount++]=(BEDraw){s->vertexCount,len,sheet,flags&3,clip,s->reference,item->cut,item->world};
    const csmVector2 *pos=csmGetDrawableVertexPositions(m)[i],*uv=csmGetDrawableVertexUvs(m)[i];
    const unsigned short *indices=csmGetDrawableIndices(m)[i];
    Vertex v={0};
    memcpy(v.multiply,csmGetDrawableMultiplyColors(m)+i,16);
    memcpy(v.screen,csmGetDrawableScreenColors(m)+i,16);
    v.pos[3]=item->world;v.uv[2]=opacity;v.uv[3]=(clip==1);
    Vertex *dst=s->vertices+s->vertexCount;
    for(int k=0;k<len;k++){
        unsigned j=indices[k];Vec p=add(t.o,add(mul(t.x,pos[j].X),mul(t.y,pos[j].Y)));
        v.pos[0]=p.x;v.pos[1]=p.y;v.pos[2]=p.z;v.uv[0]=uv[j].X;v.uv[1]=1-uv[j].Y;
        dst[k]=v;
    }
    s->vertexCount+=len;return 1;
}
static int emit(BEStage *s,Instance *item,float aspect){
    Model *a=item->asset;csmModel *m=a->model;const float *v=item->values;
    if(!item->enabled||!v[0]||v[4]<=0)return 1;
    memcpy(csmGetParameterValues(m),v+6,a->params*4);
    if(a->parts)memcpy(csmGetPartOpacities(m),v+6+a->params,a->parts*4);
    csmResetDrawableDynamicFlags(m);csmUpdateModel(m);if(csmGetLastError(m))return 0;
    float k=v[3]*(item->world?1/a->size.Y:fminf(aspect/a->size.X,1/a->size.Y));
    float cs=cosf(v[5]),sn=sinf(v[5]);
    Transform t=compose(item->basis,(Transform){{(v[1]-.5f)*(item->world?1:aspect),.5f-v[2],0},
        {k*cs,k*sn,0},{-k*sn,k*cs,0},{0,0,1}});
    t.o=add(t.o,add(mul(t.x,a->origin.X-a->size.X*.5f),mul(t.y,a->size.Y*.5f-a->origin.Y)));
    t.x=mul(t.x,a->ppu);t.y=mul(t.y,a->ppu);
    if(!item->world){
        t=compose((Transform){{-1,1,0},{2/aspect,0,0},{0,2,0},{0,0,0}},t);
    }
    const int *order=csmGetRenderOrders(m);
    memset(a->order,0xff,a->n*sizeof(int));
    for(int i=0;i<a->n;i++){
        int p=order[i];if(p<0||p>=a->n||a->order[p]!=-1)return 0;
        a->order[p]=i;
    }
    for(int k=0;k<a->n;k++){
        int i=a->order[k],n=csmGetDrawableMaskCounts(m)[i],clip=0;
        float opacity=csmGetDrawableOpacities(m)[i]*v[4];
        if(!(csmGetDrawableDynamicFlags(m)[i]&1)||opacity<=0)continue;
        if(n){
            if(++s->reference>255)return 0;
            for(int j=0;j<n;j++)if(!part(s,item,t,csmGetDrawableMasks(m)[i][j],1,1))return 0;
            clip=(csmGetDrawableConstantFlags(m)[i]&8)?3:2;
        }
        if(!part(s,item,t,i,opacity,clip))return 0;
    }
    return 1;
}
static int later(const Instance *a,const Instance *b){
    if(a->world!=b->world)return a->world<b->world;
    if(a->world&&a->depth!=b->depth)return a->depth<b->depth;
    if(!a->world&&a->cut!=b->cut)return a->cut>b->cut;
    return a->layer>b->layer;
}
int be_prepare(BEStage *s,int w,int h,const float *v,int n,int sprites,const float *vp,float yaw){
    if(!s||w<=0||h<=0||!v||n<2||n>32768)return -1;
    for(int i=0;i<n;i++)if(!isfinite(v[i])||fabsf(v[i])>16777216)return -1;
    float aspect=(float)w/h;
    Instance items[32]={0};int order[32]={0};
    s->drawCount=s->vertexCount=s->reference=0;
    int scene=v[0]==-10,total=scene?(int)v[1]:1,offset=scene?2:0;
    if(total<0||total>32)return -1;
    const float legacy[16]={1,0,0,0,-1,-1,.5f,.5f,0,1,1,1,0,0,0,0};
    for(int i=0;i<total;i++){
        if(scene&&offset+16>n)return -1;
        const float *f=scene?v+offset:legacy;Instance *it=items+i;
        int model=(int)f[1],parent=(int)f[5];
        if(model<0||model>=s->count||parent>=i||parent< -1)return -1;
        Model *a=it->asset=s->models+model;
        int length=6+a->params+a->parts;
        if(scene){if(f[15]!=length)return -1;offset+=16;}
        if(length>n-offset)return -1;
        it->values=v+offset;offset+=length;
        it->layer=(int)f[3];it->cut=f[4]<0?1024:(int)f[4];
        it->world=(int)f[2]&1;it->enabled=!((int)f[2]&2);
        if(sprites&&it->world)return -1;
        it->basis=local(f,it->world,aspect);
        if(((int)f[2]&4)!=0){
            if(it->world||parent!=-1)return -1;
            const float fit=fminf(aspect/a->size.X,1/a->size.Y);
            it->basis.o.x=aspect*f[6]+.5f*fit*a->size.X*fabsf(f[9]);
            it->basis.o.y=f[7]-1+.5f*fit*a->size.Y*fabsf(f[10]);
        }
        if(parent>=0){
            it->basis=compose(items[parent].basis,it->basis);
            it->enabled&=items[parent].enabled;
        }
        // Transparent meshes read scene depth. Sort centers back to front,
        // so coplanar art meshes never fight their own previous fragments.
        if(it->world){
            if(!vp)return -1;
            Vec p=it->basis.o;
            float x=cosf(yaw)*p.x+sinf(yaw)*p.z,z=cosf(yaw)*p.z-sinf(yaw)*p.x;
            float cw=vp[3]*x+vp[7]*p.y+vp[11]*z+vp[15];
            it->depth=cw>0?(vp[2]*x+vp[6]*p.y+vp[10]*z+vp[14])/cw:1;
        }
        int j=i;
        while(j&&later(items+order[j-1],it)){order[j]=order[j-1];j--;}
        order[j]=i;
    }
    if(offset!=n)return -1;
    for(int i=0;i<total;i++)if(!emit(s,items+order[i],aspect))return -1;
    return s->drawCount;
}
const BEDraw *be_draws(const BEStage *s){return s->commands;}
const void *be_vertices(const BEStage *s){return s->vertices;}
int be_vertex_bytes(const BEStage *s){return (int)(s->vertexCount*sizeof(Vertex));}
