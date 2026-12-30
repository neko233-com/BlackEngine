#include <metal_stdlib>
using namespace metal;
// BPI1 32-byte records, header skipped by host offset. No CPU vertex array.
struct PixelInstance {
    int4 bounds;
    uchar4 rgba;
    uint slot;
    uint source;
    uint additive;
};
struct PixelVertex {
    float4 position [[position]];
    float4 color;
};
vertex PixelVertex particleVertex(uint vid [[vertex_id]], uint iid [[instance_id]],
    const device PixelInstance *instances [[buffer(0)]],
    constant uint2 &dims [[buffer(1)]]) {
    const uint corners[6]={0,1,2,2,1,3};
    const uint corner=corners[vid];
    const PixelInstance p=instances[iid];
    const float x=float((corner&1u)!=0u?p.bounds.z:p.bounds.x);
    const float y=float((corner&2u)!=0u?p.bounds.w:p.bounds.y);
    PixelVertex out;
    out.position=float4(x*2.0f/float(dims.x)-1.0f,1.0f-y*2.0f/float(dims.y),0.0f,1.0f);
    out.color=float4(p.rgba)/255.0f;
    return out;
}
fragment float4 particleFragment(PixelVertex in [[stage_in]]) {
    return in.color;
}
