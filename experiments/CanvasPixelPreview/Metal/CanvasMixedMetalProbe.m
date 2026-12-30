#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <CommonCrypto/CommonDigest.h>
#include <stdint.h>
#include <string.h>
#include <stdio.h>

typedef struct {
    const char *name;
    uint32_t count,runs;
    uint64_t generation;
    NSUInteger size;
    const char *wireSHA,*rgbSHA;
} Fixture;
static const Fixture fixtures[]={
    {"front",4,4,1,168,"f06602f835da4c32b0c8ee10b978d5e4618b530e3a5af53d3655002f1270199f","4414c671c6ac8c219b4b221c0c4da098bb33b23e43d6c0a5b6929ec223ae0282"},
    {"back",4,4,2,168,"c5e94c2ea90f8e576118e2df1065553cfaaa2d0c912c9b8ed21634957433f5ae","689b2dbadaf45a02ea47cd182aef610811a0e133dde9055bdb361dc3445acfc2"},
};
static const NSUInteger shaderSize=992;
static const char *shaderSHA="165ab5baebd91b95e2b8933086bd1c64fa6912114cc857a3f3441e048186bb8a";
static uint32_t u32(const uint8_t *p){
    return (uint32_t)p[0]|((uint32_t)p[1]<<8)|((uint32_t)p[2]<<16)|((uint32_t)p[3]<<24);
}
static uint64_t u64(const uint8_t *p){return (uint64_t)u32(p)|((uint64_t)u32(p+4)<<32);}
static NSString *digest(NSData *data){
    unsigned char bytes[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(data.bytes,(CC_LONG)data.length,bytes);
    char hex[65];for(unsigned i=0;i<32;i++)snprintf(hex+2*i,3,"%02x",bytes[i]);
    return [NSString stringWithUTF8String:hex];
}
static NSData *exact(NSString *path,NSUInteger size,const char *sha){
    NSError *error=nil;
    NSDictionary *a=[[NSFileManager defaultManager] attributesOfItemAtPath:path error:&error];
    if(!a||![a[NSFileType] isEqualToString:NSFileTypeRegular]||[a[NSFileSize] unsignedLongLongValue]!=size){fprintf(stderr,"pre-GPU extent mismatch\n");return nil;}
    NSData *d=[NSData dataWithContentsOfFile:path options:0 error:&error];
    if(!d||d.length!=size||![digest(d) isEqualToString:[NSString stringWithUTF8String:sha]]){fprintf(stderr,"pre-GPU SHA mismatch\n");return nil;}
    return d;
}
static BOOL sameParticleRun(const uint8_t *p,const uint8_t *q){
    return u32(p+20)!=UINT32_MAX&&u32(q+20)!=UINT32_MAX&&u32(p+24)==u32(q+24)&&u32(p+28)==u32(q+28);
}
static BOOL valid(NSData *d,const Fixture *f){
    const uint8_t *p=d.bytes;
    if(d.length<40||memcmp(p,"CMP1",4)||u32(p+4)!=8||u32(p+8)!=8||u32(p+12)!=f->count||
       u32(p+16)!=2||u32(p+20)!=2||u32(p+24)!=f->runs||u32(p+28)!=32||u64(p+32)!=f->generation||
       f->count!=4||d.length!=40+32*(NSUInteger)f->count)return NO;
    uint32_t runs=0,ordinary=0,particles=0;const uint8_t *last=NULL;
    for(uint32_t i=0;i<f->count;i++){
        const uint8_t *r=p+40+32*(NSUInteger)i;
        uint32_t x0=u32(r),y0=u32(r+4),x1=u32(r+8),y1=u32(r+12),slot=u32(r+20),source=u32(r+24),blend=u32(r+28);
        if(x0>=x1||y0>=y1||x1>8||y1>8||!r[19]||blend>1)return NO;
        if(slot==UINT32_MAX){if(source!=UINT32_MAX||r[19]!=255||blend!=0)return NO;ordinary++;}
        else {if(slot>=131072||source>INT32_MAX)return NO;particles++;}
        if(!last||!sameParticleRun(last,r))runs++;
        last=r;
    }
    return ordinary==2&&particles==2&&runs==f->runs;
}
static id<MTLRenderPipelineState> pipeline(id<MTLDevice> device,id<MTLLibrary> lib,BOOL additive){
    MTLRenderPipelineDescriptor *d=[MTLRenderPipelineDescriptor new];
    d.vertexFunction=[lib newFunctionWithName:@"particleVertex"];d.fragmentFunction=[lib newFunctionWithName:@"particleFragment"];
    if(!d.vertexFunction||!d.fragmentFunction)return nil;
    MTLRenderPipelineColorAttachmentDescriptor *a=d.colorAttachments[0];
    a.pixelFormat=MTLPixelFormatRGBA8Unorm;a.blendingEnabled=YES;
    a.sourceRGBBlendFactor=MTLBlendFactorSourceAlpha;
    a.destinationRGBBlendFactor=additive?MTLBlendFactorOne:MTLBlendFactorOneMinusSourceAlpha;
    a.rgbBlendOperation=MTLBlendOperationAdd;
    a.sourceAlphaBlendFactor=additive?MTLBlendFactorZero:MTLBlendFactorOne;
    a.destinationAlphaBlendFactor=additive?MTLBlendFactorOne:MTLBlendFactorOneMinusSourceAlpha;
    a.alphaBlendOperation=MTLBlendOperationAdd;
    NSError *e=nil;id<MTLRenderPipelineState> p=[device newRenderPipelineStateWithDescriptor:d error:&e];
    if(!p)fprintf(stderr,"Metal pipeline failed: %s\n",e.localizedDescription.UTF8String);return p;
}
static BOOL render(id<MTLDevice> device,id<MTLCommandQueue> queue,id<MTLRenderPipelineState> alpha,id<MTLRenderPipelineState> add,NSData *packet,NSData *expected,const Fixture *f){
    const NSUInteger w=8,h=8,stride=256;
    MTLTextureDescriptor *td=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:w height:h mipmapped:NO];
    td.storageMode=MTLStorageModePrivate;td.usage=MTLTextureUsageRenderTarget;
    id<MTLTexture> target=[device newTextureWithDescriptor:td];
    id<MTLBuffer> instances=[device newBufferWithBytes:(const uint8_t*)packet.bytes+40 length:packet.length-40 options:MTLResourceStorageModeShared];
    id<MTLBuffer> read=[device newBufferWithLength:stride*h options:MTLResourceStorageModeShared];
    if(!target||!instances||!read||!read.contents)return NO;
    memset(read.contents,0,stride*h);
    id<MTLCommandBuffer> cmd=[queue commandBuffer];if(!cmd)return NO;
    MTLRenderPassDescriptor *pass=[MTLRenderPassDescriptor renderPassDescriptor];
    pass.colorAttachments[0].texture=target;pass.colorAttachments[0].loadAction=MTLLoadActionClear;pass.colorAttachments[0].storeAction=MTLStoreActionStore;
    pass.colorAttachments[0].clearColor=MTLClearColorMake(0,0,0,1.0);
    id<MTLRenderCommandEncoder> enc=[cmd renderCommandEncoderWithDescriptor:pass];if(!enc)return NO;
    [enc setViewport:(MTLViewport){0,0,w,h,0,1}];[enc setCullMode:MTLCullModeNone];
    const uint32_t dims[2]={8,8};[enc setVertexBytes:dims length:sizeof dims atIndex:1];
    const uint8_t *p=(const uint8_t*)packet.bytes+40;uint32_t start=0,draws=0;
    while(start<f->count){
        const uint8_t *first=p+32*(NSUInteger)start;const uint32_t blend=u32(first+28);uint32_t end=start+1;
        while(end<f->count&&sameParticleRun(first,p+32*(NSUInteger)end))end++;
        [enc setRenderPipelineState:blend?add:alpha];
        [enc setVertexBuffer:instances offset:32*(NSUInteger)start atIndex:0];
        [enc drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:6 instanceCount:end-start];
        start=end;draws++;
    }
    [enc endEncoding];if(draws!=f->runs)return NO;
    id<MTLBlitCommandEncoder> blit=[cmd blitCommandEncoder];if(!blit)return NO;
    [blit copyFromTexture:target sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0,0,0) sourceSize:MTLSizeMake(w,h,1) toBuffer:read destinationOffset:0 destinationBytesPerRow:stride destinationBytesPerImage:stride*h];
    [blit endEncoding];[cmd commit];[cmd waitUntilCompleted];
    if(cmd.status!=MTLCommandBufferStatusCompleted||cmd.error){fprintf(stderr,"Metal command terminal error\n");return NO;}
    uint8_t raw[192];const uint8_t *gpu=read.contents;const uint8_t *ref=expected.bytes;
    unsigned mismatches=0,maxDelta=0;BOOL alphaAndPadding=YES;
    for(NSUInteger y=0;y<h;y++){
        for(NSUInteger x=0;x<w;x++){
            const NSUInteger src=y*stride+x*4,dst=(y*w+x)*3;
            for(NSUInteger c=0;c<3;c++){raw[dst+c]=gpu[src+c];unsigned a=raw[dst+c],b=ref[dst+c],delta=a>b?a-b:b-a;if(delta){mismatches++;if(delta>maxDelta)maxDelta=delta;}}
            if(gpu[src+3]!=255)alphaAndPadding=NO;
        }
        for(NSUInteger i=w*4;i<stride;i++)if(gpu[y*stride+i]!=0)alphaAndPadding=NO;
    }
    NSData *rgb=[NSData dataWithBytes:raw length:sizeof raw];
    const BOOL equal=(mismatches==0&&alphaAndPadding&&[rgb isEqualToData:expected]);
    printf("%s instances=%u runs=%u rgb=%s mismatch=%u maxDelta=%u alphaPad=%d completed=1\n",f->name,f->count,draws,digest(rgb).UTF8String,mismatches,maxDelta,alphaAndPadding?1:0);
    if(!equal){fprintf(stderr,"actual RGB mismatch %s\n",f->name);}
    return equal;
}
int main(int argc,const char *argv[]){
 @autoreleasepool{
    if(argc!=3){fprintf(stderr,"explicit fixture dir and shader required\n");return 2;}
    NSString *dir=[NSString stringWithUTF8String:argv[1]],*shader=[NSString stringWithUTF8String:argv[2]];
    NSData *source=exact(shader,shaderSize,shaderSHA);if(!source)return 2;
    NSMutableArray<NSData*> *packets=[NSMutableArray array],*refs=[NSMutableArray array];
    for(NSUInteger i=0;i<sizeof fixtures/sizeof fixtures[0];i++){
        const Fixture *f=&fixtures[i];NSString *name=[NSString stringWithUTF8String:f->name];
        NSData *p=exact([dir stringByAppendingPathComponent:[name stringByAppendingString:@".cmp"]],f->size,f->wireSHA);
        NSData *rgb=exact([dir stringByAppendingPathComponent:[name stringByAppendingString:@".rgb"]],192,f->rgbSHA);
        if(!p||!rgb||!valid(p,f)){fprintf(stderr,"pre-GPU fixture refusal\n");return 2;}[packets addObject:p];[refs addObject:rgb];
    }
    // No device or command object until every source/plan/reference hash and header is checked.
    id<MTLDevice> device=MTLCreateSystemDefaultDevice();if(!device){fprintf(stderr,"Metal unavailable\n");return 3;}
    printf("device=%s\n",device.name.UTF8String);
    NSString *msl=[[NSString alloc] initWithData:source encoding:NSUTF8StringEncoding];NSError *error=nil;
    id<MTLLibrary> lib=[device newLibraryWithSource:msl options:nil error:&error];
    if(!lib){fprintf(stderr,"Metal shader failed: %s\n",error.localizedDescription.UTF8String);return 3;}
    id<MTLRenderPipelineState> alpha=pipeline(device,lib,NO),add=pipeline(device,lib,YES);
    id<MTLCommandQueue> queue=[device newCommandQueue];if(!alpha||!add||!queue)return 3;
    BOOL all=YES;
    for(NSUInteger i=0;i<sizeof fixtures/sizeof fixtures[0];i++){if(!render(device,queue,alpha,add,packets[i],refs[i],&fixtures[i]))all=NO;}
    printf("terminal fixtures=2 exact=%d\n",all?1:0);return all?0:4;
 }
}
