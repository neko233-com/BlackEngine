#include <metal_stdlib>
using namespace metal;
// Exact opaque 5x7 mask from a prevalidated CPT3 glyph record. No font
// lookup, sampling, shaping, floating interpolation or visible surface.
kernel void glyphMask(texture2d<float,access::read> previous [[texture(0)]],
    texture2d<float,access::write> next [[texture(1)]],
    constant uint4 &bounds [[buffer(0)]],
    constant uint4 &ink [[buffer(1)]],
    constant uint *rows [[buffer(2)]],
    uint2 gid [[thread_position_in_grid]]) {
    if(gid.x>=next.get_width()||gid.y>=next.get_height())return;
    uint4 dst=uint4(round(clamp(previous.read(gid),0.0f,1.0f)*255.0f));
    if(gid.x>=bounds.x&&gid.y>=bounds.y&&gid.x<bounds.z&&gid.y<bounds.w) {
        const uint2 local=gid-bounds.xy;
        if(local.x<5u&&local.y<7u&&((rows[local.y]>>(4u-local.x))&1u)!=0u)dst=ink;
    }
    next.write(float4(dst)/255.0f,gid);
}
