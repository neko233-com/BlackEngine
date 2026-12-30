#include <metal_stdlib>
using namespace metal;
// Own bounded same-size image proof only. Each pass writes the complete
// destination to an independent ping-pong texture; no in-place read/write.
kernel void imageFloor(texture2d<float,access::read> previous [[texture(0)]],
    texture2d<float,access::write> next [[texture(1)]],
    texture2d<uint,access::read> source [[texture(2)]],
    constant uint4 &bounds [[buffer(0)]],
    constant uint2 &sourceOffset [[buffer(1)]],
    uint2 gid [[thread_position_in_grid]]) {
    if(gid.x>=next.get_width()||gid.y>=next.get_height())return;
    uint4 dst=uint4(round(clamp(previous.read(gid),0.0f,1.0f)*255.0f));
    if(gid.x>=bounds.x&&gid.y>=bounds.y&&gid.x<bounds.z&&gid.y<bounds.w) {
        const uint2 at=gid-bounds.xy+sourceOffset;
        const uint4 src=source.read(at);
        const uint a=src.a;
        if(a!=0u) {
            dst.rgb=(src.rgb*a+dst.rgb*(255u-a))/255u;
            dst.a=255u;
        }
    }
    next.write(float4(dst)/255.0f,gid);
}
