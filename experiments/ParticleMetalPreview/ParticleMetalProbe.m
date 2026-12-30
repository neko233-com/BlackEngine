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
    {"aba",8,3,1,288,"c080e1d03274a2254ab2e65696d0b8e11f4ad75172efb6a1b2b1c1d4f45e6b4f","dbb0c26bf9f040dcd0f136bb6df21cea3afdbecb8d5d81631094eb40a61686ac"},
    {"ba",5,2,2,192,"aa81892365a7a17da5a3ccde1f28e764451bccd9ec0dbe4d9f861c0fcab7fd8e","8d060eb993c9fb5181ce75e77955930c8ab65240bb8df896f27b92d933624e6e"},
    {"ab",5,2,3,192,"072a2523e95d4dd360ee28db6be1526e7309c3bbddeb440e44ffc08eb3f8dd1e","6de0b3fc4cf360ff9107533ecce2b75058653bf146912442de9654a4ddd7c80e"},
    {"empty",0,0,3,32,"db363b40af7f78ae0e75ebd11fc9ceb629923e5dfb2abc685ffe9b1231a8a42b","6e0470288b1d60521bef400d7bfe5e6a70e6f94b476b47bb3abb673d996bad29"},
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
static BOOL valid(NSData *d,const Fixture *f){
    const uint8_t *p=d.bytes;
    if(d.length<32||memcmp(p,"BPI1",4)||u32(p+4)!=8||u32(p+8)!=6||u32(p+12)!=f->count||
       u32(p+16)!=f->runs||u32(p+20)!=32||u64(p+24)!=f->generation||
       f->count>131072||d.length!=32+32*(NSUInteger)f->count)return NO;
    uint32_t runs=0,last=UINT32_MAX;
    for(uint32_t i=0;i<f->count;i++){
        const uint8_t *r=p+32+32*(NSUInteger)i;
        uint32_t x0=u32(r),y0=u32(r+4),x1=u32(r+8),y1=u32(r+12),slot=u32(r+20),source=u32(r+24),blend=u32(r+28);
        if(x0>=x1||y0>=y1||x1>8||y1>6||!r[19]||slot>=131072||source>INT32_MAX||blend>1)return NO;
        if(blend!=last){runs++;last=blend;}
    }
    return runs==f->runs;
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
    const NSUInteger w=8,h=6,stride=256;
    MTLTextureDescriptor *td=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:w height:h mipmapped:NO];
    td.storageMode=MTLStorageModePrivate;td.usage=MTLTextureUsageRenderTarget;
    id<MTLTexture> target=[device newTextureWithDescriptor:td];
    id<MTLBuffer> instances=[device newBufferWithBytes:packet.bytes length:packet.length options:MTLResourceStorageModeShared];
    id<MTLBuffer> read=[device newBufferWithLength:stride*h options:MTLResourceStorageModeShared];
    if(!target||!instances||!read||!read.contents)return NO;
    memset(read.contents,0,stride*h);
    id<MTLCommandBuffer> cmd=[queue commandBuffer];if(!cmd)return NO;
    MTLRenderPassDescriptor *pass=[MTLRenderPassDescriptor renderPassDescriptor];
    pass.colorAttachments[0].texture=target;pass.colorAttachments[0].loadAction=MTLLoadActionClear;pass.colorAttachments[0].storeAction=MTLStoreActionStore;
    pass.colorAttachments[0].clearColor=MTLClearColorMake(8.0/255.0,16.0/255.0,24.0/255.0,1.0);
    id<MTLRenderCommandEncoder> enc=[cmd renderCommandEncoderWithDescriptor:pass];if(!enc)return NO;
    [enc setViewport:(MTLViewport){0,0,w,h,0,1}];[enc setCullMode:MTLCullModeNone];
    const uint32_t dims[2]={8,6};[enc setVertexBytes:dims length:sizeof dims atIndex:1];
    const uint8_t *p=packet.bytes;uint32_t start=0,draws=0;
    while(start<f->count){
        const uint32_t blend=u32(p+32+32*(NSUInteger)start+28);uint32_t end=start+1;
        while(end<f->count&&u32(p+32+32*(NSUInteger)end+28)==blend)end++;
        [enc setRenderPipelineState:blend?add:alpha];
        [enc setVertexBuffer:instances offset:32+32*(NSUInteger)start atIndex:0];
        [enc drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:6 instanceCount:end-start];
        start=end;draws++;
    }
    [enc endEncoding];if(draws!=f->runs)return NO;
    id<MTLBlitCommandEncoder> blit=[cmd blitCommandEncoder];if(!blit)return NO;
    [blit copyFromTexture:target sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0,0,0) sourceSize:MTLSizeMake(w,h,1) toBuffer:read destinationOffset:0 destinationBytesPerRow:stride destinationBytesPerImage:stride*h];
    [blit endEncoding];[cmd commit];[cmd waitUntilCompleted];
    if(cmd.status!=MTLCommandBufferStatusCompleted||cmd.error){fprintf(stderr,"Metal command terminal error\n");return NO;}
    uint8_t raw[144];const uint8_t *gpu=read.contents;const uint8_t *ref=expected.bytes;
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
        NSData *p=exact([dir stringByAppendingPathComponent:[name stringByAppendingString:@".bpi"]],f->size,f->wireSHA);
        NSData *rgb=exact([dir stringByAppendingPathComponent:[name stringByAppendingString:@".rgb"]],144,f->rgbSHA);
        if(!p||!rgb||!valid(p,f)){fprintf(stderr,"pre-GPU fixture refusal\n");return 2;}[packets addObject:p];[refs addObject:rgb];
    }
    // No device or command object until every source/packet/reference hash and header is checked.
    id<MTLDevice> device=MTLCreateSystemDefaultDevice();if(!device){fprintf(stderr,"Metal unavailable\n");return 3;}
    printf("device=%s\n",device.name.UTF8String);
    NSString *msl=[[NSString alloc] initWithData:source encoding:NSUTF8StringEncoding];NSError *error=nil;
    id<MTLLibrary> lib=[device newLibraryWithSource:msl options:nil error:&error];
    if(!lib){fprintf(stderr,"Metal shader failed: %s\n",error.localizedDescription.UTF8String);return 3;}
    id<MTLRenderPipelineState> alpha=pipeline(device,lib,NO),add=pipeline(device,lib,YES);
    id<MTLCommandQueue> queue=[device newCommandQueue];if(!alpha||!add||!queue)return 3;
    BOOL all=YES;
    for(NSUInteger i=0;i<sizeof fixtures/sizeof fixtures[0];i++){if(!render(device,queue,alpha,add,packets[i],refs[i],&fixtures[i]))all=NO;}
    printf("terminal fixtures=4 exact=%d\n",all?1:0);return all?0:4;
 }
}
