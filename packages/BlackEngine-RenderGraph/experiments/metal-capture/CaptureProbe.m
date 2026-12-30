#import <Foundation/Foundation.h>
#include <assert.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include "GuiCaptureProvider.h"
// Developer witness only: compile the exact provider in this TU so the
// harness can hold its private copy queue behind a real MTLSharedEvent.
// No test-only operation is added to the provider ABI.
#import "GuiMetalProvider.m"
enum { W=7,H=5,PITCH=256,SIZE=PITCH*H };
static void put16(uint8_t *p,uint16_t v){p[0]=(uint8_t)v;p[1]=(uint8_t)(v>>8);}
static void put32(uint8_t *p,uint32_t v){for(int i=0;i<4;i++)p[i]=(uint8_t)(v>>(8*i));}
static uint64_t tick(void){struct timespec t;assert(clock_gettime(CLOCK_MONOTONIC,&t)==0);return (uint64_t)t.tv_sec*1000000000ULL+t.tv_nsec;}
static int64_t surface(void){int64_t h=0;assert(wg_gui_open(W,H,1,0,&h)==WG_OK&&h>0);return h;}
static int64_t clear_frame(int64_t h,uint32_t rgb){
    uint8_t p[32]={0};memcpy(p,"WGDL",4);put16(p+4,1);put16(p+6,32);put32(p+8,W);put32(p+12,H);put32(p+20,rgb);
    assert(wg_gui_submit(h,p,sizeof(p))==WG_OK);int64_t gen=0;assert(wg_gui_frame_generation(h,&gen)==WG_OK&&gen>0);return gen;
}
static int64_t start_capture(int64_t h){int64_t c=0,size=0;int32_t stride=0;assert(wg_gui_capture_open(h,2,2*SIZE,&c,&stride,&size)==WG_OK&&c>0&&stride==PITCH&&size==SIZE);return c;}
static int64_t submit(int64_t c,int64_t gen,int64_t us){
    int64_t ticket=0;uint64_t begin=tick();assert(wg_gui_capture_submit(c,gen,us,&ticket)==WG_OK&&ticket>0);
    printf("actual capture enqueue_ns=%llu\n",(unsigned long long)(tick()-begin));return ticket;
}
static void ready(int64_t session,int64_t ticket,int64_t generation,int64_t captureUs){
    for(int i=0;i<10000;i++){
        int32_t state=0;int64_t gen=0,time=0;assert(wg_gui_capture_poll(session,ticket,&state,&gen,&time)==WG_OK);
        assert(gen==generation&&time==captureUs);if(state==WGC_POLL_READY)return;assert(state==WGC_POLL_PENDING);usleep(1000);
    }assert(!"bounded real Metal fence timeout");
}
static void pixels(const uint8_t *b,uint8_t red,uint8_t green,uint8_t blue){
    for(int y=0;y<H;y++){
        for(int x=0;x<W;x++){const uint8_t *p=b+y*PITCH+x*4;assert(p[0]==red&&p[1]==green&&p[2]==blue&&p[3]==255);}
        for(int i=W*4;i<PITCH;i++)assert(b[y*PITCH+i]==0);
    }
}
static id<MTLSharedEvent> hold_copy_queue(int64_t session){
    pthread_mutex_lock(&mutex);WGCap *c=nil;assert(capture_find_locked(session,&c)==WG_OK);
    id<MTLSharedEvent> gate=[c.queue.device newSharedEvent];assert(gate);
    id<MTLCommandBuffer> blocker=[c.queue commandBuffer];assert(blocker);
    [blocker encodeWaitForEvent:gate value:1];[blocker commit];
    pthread_mutex_unlock(&mutex);return gate;
}
static void pending(int64_t c,int64_t t,int64_t expectedGen,int64_t expectedUs){
    int32_t state=0;int64_t gen=0,us=0;assert(wg_gui_capture_poll(c,t,&state,&gen,&us)==WG_OK);
    assert(state==WGC_POLL_PENDING&&gen==expectedGen&&us==expectedUs);
    uint8_t sentinel[SIZE];memset(sentinel,0x5a,sizeof(sentinel));size_t written=99;
    assert(wg_gui_capture_read(c,t,sentinel,sizeof(sentinel),&written)==WGC_PENDING&&written==0&&sentinel[0]==0x5a);
    assert(wg_gui_capture_discard(c,t)==WGC_PENDING);
}
static id<MTLSharedEvent> exitGate;
typedef struct{int64_t session,ticket;} Foreign;
static void *foreign(void *arg){
    Foreign *f=arg;int32_t state=77;int64_t gen=77,us=77;
    assert(wg_gui_capture_poll(f->session,f->ticket,&state,&gen,&us)==WG_OWNER&&state==0&&gen==0&&us==0);
    assert(wg_gui_capture_close(f->session)==WG_OWNER);return NULL;
}
static void *owner_exits(void *arg){
    int64_t *stale=arg;@autoreleasepool{
        int64_t h=surface();int64_t gen=clear_frame(h,0x0000ff);
        stale[0]=start_capture(h);exitGate=hold_copy_queue(stale[0]);stale[1]=submit(stale[0],gen,1);pending(stale[0],stale[1],gen,1);
        assert(wg_gui_close(h)==WG_OK);
        // No capture close/read: TLS owner-exit must retire pending work
        // only when actual command status is terminal.
    }return NULL;
}
int main(void){@autoreleasepool{
    int64_t h=surface();int64_t gen=0;assert(wg_gui_frame_generation(h,&gen)==WG_NO_FRAME&&gen==0);
    int64_t c=0,size=0;int32_t stride=0;
    assert(wg_gui_capture_open(h,2,2*SIZE-1,&c,&stride,&size)==WG_LIMIT&&c==0&&stride==0&&size==0);
    c=start_capture(h);int64_t impossible=0;
    assert(wg_gui_capture_submit(c,1,0,&impossible)==WG_NO_FRAME&&impossible==0);
    int64_t g1=clear_frame(h,0xff0000);id<MTLSharedEvent> gate=hold_copy_queue(c);int64_t t1=submit(c,g1,10);pending(c,t1,g1,10);
    Foreign f={c,t1};pthread_t outsider;assert(!pthread_create(&outsider,NULL,foreign,&f));assert(!pthread_join(outsider,NULL));
    int64_t g2=clear_frame(h,0x00ff00);assert(g2==g1+1);int64_t t2=submit(c,g2,20);assert(t2!=t1);
    assert(wg_gui_capture_submit(c,g1,21,&impossible)==WGC_FRAME_CHANGED&&impossible==0);
    assert(wg_gui_capture_submit(c,g2,20,&impossible)==WG_INVALID&&impossible==0);
    assert(wg_gui_capture_submit(c,g2,21,&impossible)==WGC_BUSY&&impossible==0);
    assert(wg_gui_capture_close(c)==WGC_BUSY);
    assert(wg_gui_close(h)==WG_OK);
    assert(wg_gui_capture_submit(c,g2,22,&impossible)==WG_STALE&&impossible==0);
    // Real copy queue remains blocked while the independent render queue
    // completed a second owned frame and source was closed.
    pending(c,t1,g1,10);gate.signaledValue=1;
    ready(c,t1,g1,10);ready(c,t2,g2,20);
    uint8_t out[SIZE];memset(out,0x5a,sizeof(out));size_t written=99;
    assert(wg_gui_capture_read(c,t2,out,sizeof(out),&written)==WGC_BUSY&&written==0&&out[0]==0x5a);
    assert(wg_gui_capture_read(c,t1,out,sizeof(out)-1,&written)==WG_LIMIT&&written==0&&out[0]==0x5a);
    assert(wg_gui_capture_read(c,t1,out,sizeof(out),&written)==WG_OK&&written==SIZE);pixels(out,255,0,0);
    memset(out,0x5a,sizeof(out));assert(wg_gui_capture_read(c,t1,out,sizeof(out),&written)==WG_STALE&&written==0&&out[0]==0x5a);
    assert(wg_gui_capture_read(c,t2,out,sizeof(out),&written)==WG_OK&&written==SIZE);pixels(out,0,255,0);
    assert(wg_gui_capture_close(c)==WG_OK&&wg_gui_capture_close(c)==WG_STALE);
    printf("actual two retained committed Metal targets, ordered fences, exact padded RGBA PASS\n");
    int64_t stale[2]={0};pthread_t dying;assert(!pthread_create(&dying,NULL,owner_exits,stale));assert(!pthread_join(dying,NULL));
    int32_t state=0;int64_t time=0;assert(wg_gui_capture_poll(stale[0],stale[1],&state,&gen,&time)==WG_STALE);
    // Fill the exact four session slots after owner exit. If the retired
    // copy is still pending, wait only in this test for actual fence/reap.
    h=surface();int64_t contexts[4]={0};
    for(int i=0;i<3;i++){assert(wg_gui_capture_open(h,2,2*SIZE,&contexts[i],&stride,&size)==WG_OK&&contexts[i]>0);}
    assert(wg_gui_capture_open(h,2,2*SIZE,&contexts[3],&stride,&size)==WG_CAP&&contexts[3]==0);
    // Owner is gone but actual copy fence was held, so slot can't be reused.
    exitGate.signaledValue=1;exitGate=nil;
    int code=WG_CAP,tries=0;while(code==WG_CAP&&tries++<10000){code=wg_gui_capture_open(h,2,2*SIZE,&contexts[3],&stride,&size);if(code==WG_CAP)usleep(1000);}
    assert(code==WG_OK&&contexts[3]>0);
    int64_t extra=0;assert(wg_gui_capture_open(h,2,2*SIZE,&extra,&stride,&size)==WG_CAP&&extra==0);
    gen=clear_frame(h,0x0000ff);int64_t t=submit(contexts[0],gen,1);ready(contexts[0],t,gen,1);
    assert(wg_gui_capture_discard(contexts[0],t)==WG_OK&&wg_gui_capture_discard(contexts[0],t)==WG_STALE);
    for(int i=0;i<4;i++)assert(wg_gui_capture_close(contexts[i])==WG_OK);
    assert(wg_gui_close(h)==WG_OK);
    printf("actual owner-exit retirement, bounded slot reallocation, terminal discard PASS\n");
    return 0;
}}
