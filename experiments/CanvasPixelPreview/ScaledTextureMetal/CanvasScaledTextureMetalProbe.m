#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <CommonCrypto/CommonDigest.h>
#include <stdint.h>
#include <string.h>
#include <stdio.h>

typedef struct { const char *name;uint64_t generation;const char *wireSHA,*rgbSHA; } Fixture;
static const Fixture fixtures[]={
 {"image-top",1,"44e518ba129fe10a707aee4338598d3c6a763842d81419c037add357ab2da263","af189fedc64d13c352822acd3db60d3440ae5cb14f21b0bab57cd671bc3a8359"},
 {"back-top",2,"6309b1f963f27f2d7217d408908fc130f16094619a4e370113d19930116087c5","689b2dbadaf45a02ea47cd182aef610811a0e133dde9055bdb361dc3445acfc2"},
};
static const NSUInteger particleSize=992,floorSize=2124;
static const char *particleSHA="165ab5baebd91b95e2b8933086bd1c64fa6912114cc857a3f3441e048186bb8a";
static const char *floorSHA="c39b1dd0834b1662d3d9d38e8c1fda34a3c2e12103bdc945333cf46df181ffee";
static uint32_t u32(const uint8_t *p){return (uint32_t)p[0]|((uint32_t)p[1]<<8)|((uint32_t)p[2]<<16)|((uint32_t)p[3]<<24);}
static int64_t s32(const uint8_t *p){const uint32_t v=u32(p);return v<=INT32_MAX?(int64_t)v:(int64_t)v-4294967296LL;}
static uint64_t u64(const uint8_t *p){return (uint64_t)u32(p)|((uint64_t)u32(p+4)<<32);}
static NSString *digest(NSData *data){
 unsigned char bytes[CC_SHA256_DIGEST_LENGTH];CC_SHA256(data.bytes,(CC_LONG)data.length,bytes);
 char hex[65];for(unsigned i=0;i<32;i++)snprintf(hex+2*i,3,"%02x",bytes[i]);return [NSString stringWithUTF8String:hex];
}
static NSData *exact(NSString *path,NSUInteger size,const char *sha){
 NSError *error=nil;NSDictionary *a=[[NSFileManager defaultManager] attributesOfItemAtPath:path error:&error];
 if(!a||![a[NSFileType] isEqualToString:NSFileTypeRegular]||[a[NSFileSize] unsignedLongLongValue]!=size){fprintf(stderr,"pre-GPU extent mismatch\n");return nil;}
 NSData *d=[NSData dataWithContentsOfFile:path options:0 error:&error];
 if(!d||d.length!=size||![digest(d) isEqualToString:[NSString stringWithUTF8String:sha]]){fprintf(stderr,"pre-GPU SHA mismatch\n");return nil;}return d;
}
static BOOL sameParticle(const uint8_t *a,const uint8_t *b){
 return u32(a+32)==1&&u32(b+32)==1&&u32(a+24)==u32(b+24)&&u32(a+28)==u32(b+28);
}
static BOOL valid(NSData *d,const Fixture *f){
 if(d.length!=280)return NO;const uint8_t *p=d.bytes;
 if(memcmp(p,"CPT2",4)||u32(p+4)!=8||u32(p+8)!=8||u32(p+12)!=3||u32(p+16)!=1||
    u32(p+20)!=1||u32(p+24)!=1||u32(p+28)!=3||u32(p+32)!=64||u64(p+36)!=f->generation||u32(p+44)!=24)return NO;
 const uint8_t *t=p+240;if(u32(t)!=3||u32(t+4)!=2||u32(t+8)!=0||u32(t+12)!=24)return NO;
 uint32_t counts[3]={0,0,0},runs=0;const uint8_t *prior=NULL;
 for(unsigned i=0;i<3;i++){
  const uint8_t *r=p+48+64*i;uint32_t x=u32(r),y=u32(r+4),right=u32(r+8),bottom=u32(r+12);
  uint32_t slot=u32(r+20),source=u32(r+24),blend=u32(r+28),kind=u32(r+32),tex=u32(r+36),sx=u32(r+40),sy=u32(r+44);
  if(x>=right||y>=bottom||right>8||bottom>8||!r[19]||kind>2||blend>1)return NO;
  const int64_t fx=s32(r+48),fy=s32(r+52);const uint32_t fw=u32(r+56),fh=u32(r+60);
  if(kind==0){if(slot!=UINT32_MAX||source!=UINT32_MAX||blend||tex!=UINT32_MAX||sx||sy||r[19]!=255||fx||fy||fw||fh)return NO;}
  if(kind==1){if(slot!=0||source!=2||tex!=UINT32_MAX||sx||sy||fx||fy||fw||fh)return NO;}
  if(kind==2){
   if(slot!=UINT32_MAX||source!=1||tex!=0||blend||r[16]!=255||r[17]!=255||r[18]!=255||r[19]!=255||
      fx< -1000000||fx>1000000||fy< -1000000||fy>1000000||fw<1||fw>4096||fh<1||fh>4096||
      (int64_t)x-fx!=(int64_t)sx||(int64_t)y-fy!=(int64_t)sy||sx>fw||sy>fh||right-x>fw-sx||bottom-y>fh-sy)return NO;
  }
  counts[kind]++;if(!prior||!sameParticle(prior,r))runs++;prior=r;
 }
 return counts[0]==1&&counts[1]==1&&counts[2]==1&&runs==3;
}
static id<MTLRenderPipelineState> renderPipeline(id<MTLDevice> d,id<MTLLibrary> lib,BOOL additive){
 MTLRenderPipelineDescriptor *p=[MTLRenderPipelineDescriptor new];
 p.vertexFunction=[lib newFunctionWithName:@"particleVertex"];p.fragmentFunction=[lib newFunctionWithName:@"particleFragment"];
 if(!p.vertexFunction||!p.fragmentFunction)return nil;
 MTLRenderPipelineColorAttachmentDescriptor *a=p.colorAttachments[0];
 a.pixelFormat=MTLPixelFormatRGBA8Unorm;a.blendingEnabled=YES;
 a.sourceRGBBlendFactor=MTLBlendFactorSourceAlpha;a.destinationRGBBlendFactor=additive?MTLBlendFactorOne:MTLBlendFactorOneMinusSourceAlpha;
 a.rgbBlendOperation=MTLBlendOperationAdd;
 a.sourceAlphaBlendFactor=additive?MTLBlendFactorZero:MTLBlendFactorOne;
 a.destinationAlphaBlendFactor=additive?MTLBlendFactorOne:MTLBlendFactorOneMinusSourceAlpha;a.alphaBlendOperation=MTLBlendOperationAdd;
 NSError *e=nil;id<MTLRenderPipelineState> result=[d newRenderPipelineStateWithDescriptor:p error:&e];
 if(!result)fprintf(stderr,"render pipeline unavailable\n");return result;
}
static id<MTLTexture> target(id<MTLDevice> d,BOOL shared){
 MTLTextureDescriptor *p=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:8 height:8 mipmapped:NO];
 p.storageMode=shared?MTLStorageModeShared:MTLStorageModePrivate;p.usage=MTLTextureUsageRenderTarget|MTLTextureUsageShaderRead|MTLTextureUsageShaderWrite;
 p.hazardTrackingMode=MTLHazardTrackingModeTracked;return [d newTextureWithDescriptor:p];
}
static id<MTLTexture> sourceTexture(id<MTLDevice> d,const uint8_t *bytes){
 MTLTextureDescriptor *p=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Uint width:3 height:2 mipmapped:NO];
 p.storageMode=MTLStorageModeShared;p.usage=MTLTextureUsageShaderRead;p.hazardTrackingMode=MTLHazardTrackingModeTracked;
 id<MTLTexture> t=[d newTextureWithDescriptor:p];if(!t)return nil;
 [t replaceRegion:MTLRegionMake2D(0,0,3,2) mipmapLevel:0 withBytes:bytes bytesPerRow:12];return t;
}
static BOOL compute(id<MTLCommandBuffer> cmd,id<MTLComputePipelineState> pipe,id<MTLTexture> prev,id<MTLTexture> next,id<MTLTexture> src,const uint32_t *bounds,const uint32_t *offset,const uint32_t *full){
 if(!prev||!next||prev==next||!src||pipe.maxTotalThreadsPerThreadgroup<64)return NO;
 id<MTLComputeCommandEncoder> e=[cmd computeCommandEncoder];if(!e)return NO;
 [e setComputePipelineState:pipe];[e setTexture:prev atIndex:0];[e setTexture:next atIndex:1];[e setTexture:src atIndex:2];
 [e setBytes:bounds length:16 atIndex:0];[e setBytes:offset length:8 atIndex:1];[e setBytes:full length:8 atIndex:2];
 [e dispatchThreads:MTLSizeMake(8,8,1) threadsPerThreadgroup:MTLSizeMake(8,8,1)];[e endEncoding];return YES;
}
static BOOL clear(id<MTLCommandBuffer> cmd,id<MTLTexture> t){
 MTLRenderPassDescriptor *p=[MTLRenderPassDescriptor renderPassDescriptor];p.colorAttachments[0].texture=t;
 p.colorAttachments[0].loadAction=MTLLoadActionClear;p.colorAttachments[0].storeAction=MTLStoreActionStore;
 p.colorAttachments[0].clearColor=MTLClearColorMake(0,0,0,1);
 id<MTLRenderCommandEncoder> e=[cmd renderCommandEncoderWithDescriptor:p];if(!e)return NO;[e endEncoding];return YES;
}
static BOOL draw(id<MTLDevice> d,id<MTLCommandBuffer> cmd,id<MTLTexture> t,id<MTLRenderPipelineState> pipe,const uint8_t *records,uint32_t start,uint32_t end){
 // Compact only the admitted nonimage record prefix to the existing exact
 // 32-byte instance ABI. No CPU vertex array or raster fallback.
 uint8_t buf[96];if(start>=end||end>3)return NO;
 for(uint32_t i=start;i<end;i++)memcpy(buf+32*(i-start),records+64*i,32);
 id<MTLBuffer> instances=[d newBufferWithBytes:buf length:32*(end-start) options:MTLResourceStorageModeShared];if(!instances)return NO;
 MTLRenderPassDescriptor *p=[MTLRenderPassDescriptor renderPassDescriptor];p.colorAttachments[0].texture=t;
 p.colorAttachments[0].loadAction=MTLLoadActionLoad;p.colorAttachments[0].storeAction=MTLStoreActionStore;
 id<MTLRenderCommandEncoder> e=[cmd renderCommandEncoderWithDescriptor:p];if(!e)return NO;
 const uint32_t dims[2]={8,8};[e setViewport:(MTLViewport){0,0,8,8,0,1}];[e setCullMode:MTLCullModeNone];[e setRenderPipelineState:pipe];
 [e setVertexBuffer:instances offset:0 atIndex:0];[e setVertexBytes:dims length:sizeof dims atIndex:1];
 [e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:6 instanceCount:end-start];[e endEncoding];return YES;
}
static id<MTLBuffer> readback(id<MTLDevice> d,id<MTLCommandBuffer> cmd,id<MTLTexture> t){
 id<MTLBuffer> read=[d newBufferWithLength:2048 options:MTLResourceStorageModeShared];if(!read||!read.contents)return nil;
 memset(read.contents,0,2048);
 id<MTLBlitCommandEncoder> e=[cmd blitCommandEncoder];if(!e)return nil;
 [e copyFromTexture:t sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0,0,0) sourceSize:MTLSizeMake(8,8,1) toBuffer:read destinationOffset:0 destinationBytesPerRow:256 destinationBytesPerImage:2048];[e endEncoding];return read;
}
static BOOL terminal(id<MTLCommandBuffer> cmd){[cmd commit];[cmd waitUntilCompleted];return cmd.status==MTLCommandBufferStatusCompleted&&!cmd.error;}
static BOOL roundtrip(id<MTLDevice> d,id<MTLCommandQueue> queue,id<MTLComputePipelineState> p,id<MTLTexture> actualSource){
 uint8_t bytes[256];for(unsigned i=0;i<256;i++)bytes[i]=(uint8_t)i;
 id<MTLTexture> a=target(d,YES),b=target(d,NO);if(!a||!b)return NO;
 [a replaceRegion:MTLRegionMake2D(0,0,8,8) mipmapLevel:0 withBytes:bytes bytesPerRow:32];
 id<MTLCommandBuffer> cmd=[queue commandBuffer];if(!cmd)return NO;
 const uint32_t bounds[4]={0,0,0,0},offset[2]={0,0},full[2]={1,1};
 if(!compute(cmd,p,a,b,actualSource,bounds,offset,full))return NO;
 id<MTLBuffer> read=readback(d,cmd,b);if(!read||!terminal(cmd))return NO;
 const uint8_t *data=read.contents;
 for(unsigned y=0;y<8;y++){if(memcmp(data+y*256,bytes+y*32,32))return NO;for(unsigned i=32;i<256;i++)if(data[y*256+i])return NO;}
 printf("roundtrip rgbaBytes=256 exact=1 pad=1 completed=1\n");return YES;
}
static BOOL renderFixture(id<MTLDevice> d,id<MTLCommandQueue> queue,id<MTLComputePipelineState> floor,id<MTLRenderPipelineState> alpha,id<MTLRenderPipelineState> add,NSData *packet,NSData *expected,const Fixture *f){
 const uint8_t *p=packet.bytes;const uint8_t *records=p+48;
 id<MTLTexture> src=sourceTexture(d,p+256);id<MTLTexture> cur=target(d,NO),next=target(d,NO);
 id<MTLCommandBuffer> cmd=[queue commandBuffer];if(!src||!cur||!next||!cmd||!clear(cmd,cur))return NO;
 uint32_t start=0,runs=0,images=0,instances=0;
 while(start<3){
  const uint8_t *r=records+64*start;uint32_t end=start+1;
  if(u32(r+32)==2){
   const uint32_t bounds[4]={u32(r),u32(r+4),u32(r+8),u32(r+12)},offset[2]={u32(r+40),u32(r+44)},full[2]={u32(r+56),u32(r+60)};
   if(!compute(cmd,floor,cur,next,src,bounds,offset,full))return NO;
   id<MTLTexture> temp=cur;cur=next;next=temp;images++;
  }else{
   while(end<3&&sameParticle(r,records+64*end))end++;
   if(!draw(d,cmd,cur,u32(r+28)?add:alpha,records,start,end))return NO;instances+=end-start;
  }
  start=end;runs++;
 }
 if(runs!=3||images!=1||instances!=2)return NO;
 id<MTLBuffer> read=readback(d,cmd,cur);if(!read||!terminal(cmd))return NO;
 uint8_t rgb[192];const uint8_t *gpu=read.contents;const uint8_t *ref=expected.bytes;unsigned mismatch=0,maxDelta=0;BOOL alphaPad=YES;
 for(unsigned y=0;y<8;y++){
  for(unsigned x=0;x<8;x++){
   unsigned srcAt=y*256+x*4,dstAt=(y*8+x)*3;
   for(unsigned c=0;c<3;c++){rgb[dstAt+c]=gpu[srcAt+c];unsigned a=rgb[dstAt+c],b=ref[dstAt+c],delta=a>b?a-b:b-a;if(delta){mismatch++;if(delta>maxDelta)maxDelta=delta;}}
   if(gpu[srcAt+3]!=255)alphaPad=NO;
  }
  for(unsigned i=32;i<256;i++)if(gpu[y*256+i])alphaPad=NO;
 }
 NSData *result=[NSData dataWithBytes:rgb length:192];BOOL ok=mismatch==0&&alphaPad&&[result isEqualToData:expected];
 printf("%s instances=%u imagePasses=%u runs=%u rgb=%s mismatch=%u maxDelta=%u alphaPad=%d completed=1\n",f->name,instances,images,runs,digest(result).UTF8String,mismatch,maxDelta,alphaPad?1:0);
 return ok;
}
int main(int argc,const char *argv[]){
 @autoreleasepool{
  if(argc!=4){fprintf(stderr,"explicit fixture directory and two shaders required\n");return 2;}
  NSString *dir=[NSString stringWithUTF8String:argv[1]];
  NSData *particle=exact([NSString stringWithUTF8String:argv[2]],particleSize,particleSHA);
  NSData *floor=exact([NSString stringWithUTF8String:argv[3]],floorSize,floorSHA);
  if(!particle||!floor)return 2;
  NSMutableArray<NSData*> *packets=[NSMutableArray array],*refs=[NSMutableArray array];
  for(unsigned i=0;i<2;i++){
   const Fixture *f=&fixtures[i];NSString *name=[NSString stringWithUTF8String:f->name];
   NSData *wire=exact([dir stringByAppendingPathComponent:[name stringByAppendingString:@".cpt"]],280,f->wireSHA);
   NSData *rgb=exact([dir stringByAppendingPathComponent:[name stringByAppendingString:@".rgb"]],192,f->rgbSHA);
   if(!wire||!rgb||!valid(wire,f)){fprintf(stderr,"pre-GPU fixture refusal\n");return 2;}
   [packets addObject:wire];[refs addObject:rgb];
  }
  @try {
   id<MTLDevice> d=MTLCreateSystemDefaultDevice();if(!d){fprintf(stderr,"Metal unavailable\n");return 3;}
   printf("device=%s\n",d.name.UTF8String);
   NSError *error=nil;NSString *particleSource=[[NSString alloc] initWithData:particle encoding:NSUTF8StringEncoding];
   NSString *floorSource=[[NSString alloc] initWithData:floor encoding:NSUTF8StringEncoding];
   id<MTLLibrary> pl=[d newLibraryWithSource:particleSource options:nil error:&error];if(!pl){fprintf(stderr,"particle shader unavailable\n");return 3;}
   id<MTLLibrary> fl=[d newLibraryWithSource:floorSource options:nil error:&error];if(!fl){fprintf(stderr,"integer scaled shader unavailable\n");return 3;}
   id<MTLFunction> fn=[fl newFunctionWithName:@"imageScaled"];if(!fn)return 3;
   id<MTLComputePipelineState> fp=[d newComputePipelineStateWithFunction:fn error:&error];
   id<MTLRenderPipelineState> alpha=renderPipeline(d,pl,NO),add=renderPipeline(d,pl,YES);
   id<MTLCommandQueue> queue=[d newCommandQueue];if(!fp||!alpha||!add||!queue)return 3;
   const uint8_t *first=packets[0].bytes;id<MTLTexture> src=sourceTexture(d,first+256);
   if(!src||!roundtrip(d,queue,fp,src)){fprintf(stderr,"RGBA8 exact byte roundtrip refused\n");return 3;}
   for(unsigned i=0;i<2;i++)if(!renderFixture(d,queue,fp,alpha,add,packets[i],refs[i],&fixtures[i])){fprintf(stderr,"actual scaled image mixed mismatch\n");return 4;}
   printf("terminal fixtures=2 exact=1\n");return 0;
  } @catch(NSException *e){fprintf(stderr,"Metal exception: %s\n",e.name.UTF8String);return 3;}
 }
}
