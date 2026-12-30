// Developer-only, bounded headless Metal integration witness. Not a Wang
// runtime dependency or a production provider; no window/screen/device UI.
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <CommonCrypto/CommonDigest.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

static uint32_t rd(const uint8_t *p,size_t at){
    return (uint32_t)p[at]|(uint32_t)p[at+1]<<8|(uint32_t)p[at+2]<<16|(uint32_t)p[at+3]<<24;
}
static void wr(uint8_t *p,size_t at,uint32_t n){
    for(unsigned i=0;i<4;i++)p[at+i]=(uint8_t)(n>>(8*i));
}
static void fail(NSString *message){
    fprintf(stderr,"%s\n",[message UTF8String]);exit(1);
}
static const struct {const char *name,*request,*result;} pins[]={
    {"independent","e41f1d40c270ae0c9269589382f7b48623247df72c0096dc16acbfe101784f55","9be46eb0e054b9648db68487bed073fb349037786d79c27ae12b1f600af5295f"},
    {"shadow","6a632b27e0c928655b0bc0e7cd0b340b8cdc36ef60745e273d891f1cfe7e42c8","f2fc355fed991c37baeaa18021c2c9de08e4328b79ba8d7f2289875eb4256e06"},
    {"four-bounce","8c34e259ecd7b7e0b5ec79e696ffd3d6eb671086fac9fa7444fee4c0a692af67","b72c9f274c659fa0244fc7e2b8b12d0c2d5e53367b03690358ab4143827b4623"},
    {"tie-boundary","3d0c6faa4b209ca965bb42ffbcb52ea593b37d2eb2a3c618fc9ab0c59daa3b1a","f16bf8bafd88877bcfacb357aca9384504dd751bf135a5d755518078e096eed7"},
    {"tie-blocked","087ed06652545d20b61d19b082823e849f403b1ec0cf50ee6177f6315965332a","040eb0c65f10a872810881166ded5787f8f19737d03f681d03be7e91a2d79337"},
    {"saturated","54d24f9182bba9c713d5aca99b1b85be17ac08d9d86778938b22b4c4b834a68b","fa132ed3477a5c46c2a1104b08c53749a7eca3e2ab4923b62145355f11fe5dba"},
    {"short-dark","a7721328e3ef2c97e2c8b42c2627e284ad3613bec0fbe1ac3c4d9c6e83e8fc8f","11f7cde1308513af3afb11be5cf6feb7d271a090030a0ca10c51b43998a87dec"},
    {"negative-face-open","1a65217822219ce06a78cf368d94319dbecce9bde905c2c68d1b8cfa764580a3","9613a466a73b7ac8e6f0e132883e4187c10d23a92ddcad8b46802536a7660ffc"},
    {"negative-face-blocked","35c9098bcde2e009bdc220430a322a653085aff71fdf858400f536a15f5e064d","f49aaddfd5d8bd4c7cf4e09f7d7fc18a27ac0a77aee40189f607d6170d70fb1d"},
    {"negative-corner-open","f36cb5b9741c810c064750ccd4ad4737acb221154e91f3653f8f03ec6a20199d","0c78290f6e8abb04ae1af63d4143ee7902f50ec347142e67395ded241287614c"},
    {"negative-corner-blocked","e18795b4c84047ba9b2385f7df1be168e8448288066479ed5314cd1e3b4ac81a","0a5142e1a54cba3561631928994cd0b566854951089979ec3b0b6182ec9454d6"},
    {"last-step-exhausted","15c0a7dacf1c2122d5bd124728ed702dd7b071047d082f3826d69d0c239eb84a","8f8f17c948fe91590cce82b506efc2647a9c3fec3104b59f9a05a262308e857c"},
    {"last-step-open","5702bcd92cfcfac20e2f4dc7cd624274d792a1bde9fd07e510a8080a87e197aa","1de7f0a112ce37360ce6ba55dfeecca1678623cc609b6108f82ec6d4c7535255"},
};
static NSData *pinned(NSString *path,NSUInteger cap,const char *expected){
    NSError *error=nil;NSDictionary *attrs=[[NSFileManager defaultManager] attributesOfItemAtPath:path error:&error];
    if(!attrs||![attrs[NSFileType] isEqual:NSFileTypeRegular]||[attrs[NSFileSize] unsignedLongLongValue]>cap)fail(@"fixture size/type");
    NSData *data=[NSData dataWithContentsOfFile:path];
    if(!data||data.length==0||data.length>cap)fail(@"fixture size/read");
    unsigned char sha[CC_SHA256_DIGEST_LENGTH];CC_SHA256(data.bytes,(CC_LONG)data.length,sha);
    char hex[65];for(unsigned i=0;i<sizeof(sha);i++)snprintf(hex+2*i,3,"%02x",sha[i]);hex[64]=0;
    if(strcmp(hex,expected))fail(@"fixture SHA256 mismatch before GPU admission");
    return data;
}
static id<MTLComputePipelineState> pipeline(id<MTLDevice> device,id<MTLLibrary> lib,NSString *name){
    NSError *error=nil;id<MTLFunction> f=[lib newFunctionWithName:name];
    if(!f)fail([@"missing function " stringByAppendingString:name]);
    id<MTLComputePipelineState> p=[device newComputePipelineStateWithFunction:f error:&error];
    if(!p)fail([NSString stringWithFormat:@"pipeline %@: %@",name,error]);return p;
}
static void launch(id<MTLComputeCommandEncoder> e,id<MTLComputePipelineState> p,uint32_t cells){
    NSUInteger w=MIN((NSUInteger)64,p.maxTotalThreadsPerThreadgroup);
    if(!w)fail(@"invalid threadgroup");
    [e dispatchThreads:MTLSizeMake(cells,1,1) threadsPerThreadgroup:MTLSizeMake(w,1,1)];
    [e endEncoding];
}
static void compare(id<MTLDevice> device,id<MTLCommandQueue> queue,
                    id<MTLComputePipelineState> direct,id<MTLComputePipelineState> bounce,
                    NSData *input,NSData *expected,NSString *name){
    if(!input||!expected||input.length<128||input.length>131648||expected.length<72||expected.length>393288)fail(@"fixture extent");
    const uint8_t *req=input.bytes;
    if(memcmp(req,"BGI1",4)||rd(req,4)!=128||rd(req,8)!=input.length)fail(@"fixture request header");
    uint32_t cells=rd(req,32),bounces=rd(req,28);
    if(!cells||cells>32768||!bounces||bounces>4||expected.length!=72+(size_t)cells*12)fail(@"fixture bounds");
    NSUInteger n=(NSUInteger)cells*12;
    id<MTLBuffer> request=[device newBufferWithBytes:req length:input.length options:MTLResourceStorageModeShared];
    id<MTLBuffer> df=[device newBufferWithLength:n options:MTLResourceStorageModeShared];
    id<MTLBuffer> a=[device newBufferWithLength:n options:MTLResourceStorageModeShared];
    id<MTLBuffer> b=[device newBufferWithLength:n options:MTLResourceStorageModeShared];
    if(!request||!df||!a||!b||!df.contents||!a.contents||!b.contents)fail(@"allocation");
    memset(df.contents,0xA5,n);memset(a.contents,0xA5,n);memset(b.contents,0xA5,n);
    @autoreleasepool{
        id<MTLCommandBuffer> cmd=[queue commandBuffer];
        if(!cmd)fail(@"command buffer");cmd.label=[@"GI exact " stringByAppendingString:name];
        id<MTLComputeCommandEncoder> e=[cmd computeCommandEncoder];
        if(!e)fail(@"direct encoder");
        [e setComputePipelineState:direct];[e setBuffer:request offset:0 atIndex:0];[e setBuffer:df offset:0 atIndex:1];launch(e,direct,cells);
        id<MTLBuffer> previous=a,next=b;
        for(uint32_t pass=0;pass<bounces;pass++){
            e=[cmd computeCommandEncoder];if(!e)fail(@"bounce encoder");
            [e setComputePipelineState:bounce];[e setBuffer:request offset:0 atIndex:0];[e setBuffer:df offset:0 atIndex:1];
            [e setBuffer:previous offset:0 atIndex:2];[e setBuffer:next offset:0 atIndex:3];
            uint32_t flag=pass>0?1:0;[e setBytes:&flag length:sizeof(flag) atIndex:4];launch(e,bounce,cells);
            id<MTLBuffer> tmp=previous;previous=next;next=tmp;
        }
        dispatch_semaphore_t done=dispatch_semaphore_create(0);
        [cmd addCompletedHandler:^(id<MTLCommandBuffer> _) {dispatch_semaphore_signal(done);}];
        [cmd commit];
        if(dispatch_semaphore_wait(done,dispatch_time(DISPATCH_TIME_NOW,15*NSEC_PER_SEC))!=0)fail(@"GPU completion timeout; stop");
        if(cmd.status!=MTLCommandBufferStatusCompleted||cmd.error)fail([NSString stringWithFormat:@"GPU command status %ld: %@",(long)cmd.status,cmd.error]);
        NSMutableData *actual=[NSMutableData dataWithLength:72+n];uint8_t *out=actual.mutableBytes;
        memcpy(out,"BGR1",4);wr(out,4,72);wr(out,8,(uint32_t)actual.length);wr(out,12,rd(req,12));wr(out,16,rd(req,16));wr(out,20,rd(req,20));
        wr(out,24,cells);wr(out,28,bounces);wr(out,32,rd(req,44));wr(out,36,0);
        CC_SHA256(req,(CC_LONG)input.length,out+40);
        memcpy(out+72,previous.contents,n);
        if(![actual isEqualToData:expected]){
            const uint8_t *exp=expected.bytes;for(NSUInteger i=0;i<actual.length;i++)if(out[i]!=exp[i]){
                fprintf(stderr,"mismatch %s offset=%lu actual=%u expected=%u\n",name.UTF8String,(unsigned long)i,out[i],exp[i]);break;
            }
            fail(@"actual GPU bytes differ");
        }
        unsigned char sha[CC_SHA256_DIGEST_LENGTH];CC_SHA256(actual.bytes,(CC_LONG)actual.length,sha);
        printf("%s cells=%u bounces=%u work=%u complete=1 gpu_seconds=%.9f result_sha256=",name.UTF8String,cells,bounces,rd(req,44),cmd.GPUEndTime-cmd.GPUStartTime);
        for(unsigned j=0;j<sizeof(sha);j++)printf("%02x",sha[j]);puts("");fflush(stdout);
    }
}
int main(int argc,const char **argv){
    @autoreleasepool{
        if(argc!=2)fail(@"usage: MetalProbe fixture-root");
        NSString *dir=[NSString stringWithUTF8String:argv[1]];
        NSError *error=nil;
        NSData *shader=pinned([dir stringByAppendingPathComponent:@"IntegerGi.metal"],32768,"f9b161166411d4ffe4b01edd7c8e54e1302cfe8344053f0e2e8ea19f115cafef");
        NSString *source=[[NSString alloc] initWithData:shader encoding:NSUTF8StringEncoding];if(!source)fail(@"shader UTF8");
        NSMutableArray<NSData*> *requests=[NSMutableArray new],*results=[NSMutableArray new];
        for(unsigned i=0;i<sizeof(pins)/sizeof(pins[0]);i++){
            NSString *name=[NSString stringWithUTF8String:pins[i].name];
            [requests addObject:pinned([dir stringByAppendingPathComponent:[name stringByAppendingString:@".bgi"]],131648,pins[i].request)];
            [results addObject:pinned([dir stringByAppendingPathComponent:[name stringByAppendingString:@".bgr"]],393288,pins[i].result)];
        }
        id<MTLDevice> device=MTLCreateSystemDefaultDevice();if(!device)fail(@"no available Metal GPU");
        printf("actual_metal_device=%s\n",device.name.UTF8String);
        MTLCompileOptions *opt=[MTLCompileOptions new];opt.languageVersion=MTLLanguageVersion2_2;
        id<MTLLibrary> lib=[device newLibraryWithSource:source options:opt error:&error];
        if(!lib)fail([NSString stringWithFormat:@"MSL compile: %@",error]);
        id<MTLComputePipelineState> direct=pipeline(device,lib,@"gi_direct_q8");
        id<MTLComputePipelineState> bounce=pipeline(device,lib,@"gi_bounce_q8");
        id<MTLCommandQueue> queue=[device newCommandQueue];if(!queue)fail(@"queue");
        for(unsigned i=0;i<sizeof(pins)/sizeof(pins[0]);i++){
            compare(device,queue,direct,bounce,requests[i],results[i],[NSString stringWithUTF8String:pins[i].name]);
        }
        puts("headless Metal exact thirteen fixture fences/readbacks PASS");
    }
    return 0;
}
