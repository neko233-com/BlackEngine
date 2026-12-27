#include <metal_stdlib>
using namespace metal;

struct Frame { float4x4 vp; float4 light; float4 state; float4 action; float4 poses[17]; };
struct Vertex { float4 position [[position]]; float3 color; float2 uv; uint layer [[flat]]; };

static float3 yaw(float3 v, float a) {
    return float3(cos(a)*v.x + sin(a)*v.z, v.y, cos(a)*v.z - sin(a)*v.x);
}

vertex Vertex playerVertex(uint i [[vertex_id]], const device float *stream [[buffer(0)]],
                           constant Frame &f [[buffer(1)]]) {
    const device float *v = stream + 11*i;
    const float3 pivot(v[7], v[8], v[9]);
    const uint raw = uint(v[10]);
    const uint actor = raw >> 10u;
    const uint code = raw & 1023u;
    const float4 pose = actor == 0u ? float4(0) : f.poses[actor];
    const uint flags = code < 2u ? code * 7u : code - 256u;
    const float angle = ((flags & 1u) != 0u ? f.state.z : 0.0f) + pose.w;
    const float3 local = float3(v[0],v[1],v[2])-pivot;
    const float3 axis = abs(float3(v[3],v[4],v[5]));
    const float2 uv = axis.x >= max(axis.y,axis.z) ? local.zy : (axis.y >= axis.z ? local.xz : local.xy);
    float3 p = yaw(local, angle)+pivot;
    if ((flags & 1u) != 0u) p.y += f.action.x;
    const float3 n = yaw(float3(v[3],v[4],v[5]), angle);
    float4 clip = f.vp * float4(yaw(p + pose.xyz, f.poses[0].x),1);
    clip.x *= f.state.y;
    clip.xy *= f.action.y;
    clip.z = (clip.z + clip.w)*0.5f;
    if (pose.w == 100.0f) clip = float4(2,2,2,1);
    const uint rgb = uint((flags & 2u) != 0u && f.state.w >= 0 ? f.state.w : v[6]);
    float3 color = float3(rgb >> 16, (rgb >> 8) & 255, rgb & 255)/255.0f;
    const uint probe = uint(f.action.z);
    const float3 bounce = float3(probe >> 16, (probe >> 8) & 255, probe & 255) * (0.125f / 255.0f);
    color *= saturate(f.state.x + max(0.0f, dot(n, -f.light.xyz))*f.light.w + bounce);
    return Vertex{clip,color,uv,flags >> 2u};
}

fragment float4 playerFragment(Vertex v [[stage_in]], texture2d_array<float> detail [[texture(0)]]) {
    constexpr sampler tile(coord::normalized, address::repeat, filter::linear);
    if (v.layer == 0u) return float4(v.color, 1.0f);
    float4 texel = detail.sample(tile, v.uv, v.layer - 1u, level(0.0f));
    return float4(v.color * mix(float3(1.0f), texel.rgb, texel.a), 1.0f);
}

struct SpriteInstance { float4 rect; float4 paint; };
struct SpriteVertex {
    float4 position [[position]];
    float2 uv;
    uint tile [[flat]];
    uint hdLayer [[flat]];
    float4 tint [[flat]];
};

vertex SpriteVertex spriteVertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                                 device const SpriteInstance *batch [[buffer(0)]],
                                 constant float2 &size [[buffer(1)]]) {
    const float2 corners[] = { {0,0}, {1,0}, {0,1}, {0,1}, {1,0}, {1,1} };
    SpriteInstance s = batch[iid];
    float2 corner = corners[vid];
    float2 d = (corner - 0.5f) * abs(s.rect.zw) * size;
    float c = cos(s.paint.w), t = sin(s.paint.w);
    float2 point = s.rect.xy + float2(c*d.x - t*d.y, t*d.x + c*d.y) / size;
    uint color = uint(s.paint.y);
    SpriteVertex v;
    v.position = float4(point * float2(2,-2) + float2(-1,1), 0, 1);
    v.uv = float2(s.rect.z < 0 ? 1 - corner.x : corner.x, corner.y);
    uint tile = uint(s.paint.x);
    v.tile = tile;
    v.hdLayer = tile >= 4096u ? tile - 4096u : 0xFFFFFFFFu;
    v.tint = float4(float3(color >> 16, (color >> 8) & 255u, color & 255u) / 255.f, s.paint.z);
    return v;
}

fragment float4 spriteFragment(SpriteVertex v [[stage_in]], texture2d_array<float, access::read> atlas [[texture(0)]],
                                texture2d_array<float> hdMap [[texture(1)]]) {
    if (v.hdLayer != 0xFFFFFFFFu) {
        constexpr sampler hdSampler(coord::normalized, address::clamp_to_edge, filter::linear);
        return hdMap.sample(hdSampler, v.uv, v.hdLayer, level(0.0f)) * v.tint;
    }
    uint2 pixel = uint2(v.tile % 16, (v.tile / 16) & 15u) * 32u + uint2(clamp(floor(v.uv * 32.f + 1.f/8192.f), 0.f, 31.f));
    return atlas.read(pixel, 0, 0) * v.tint;
}

struct OverlayVertex { float4 position [[position]]; float2 uv; };

vertex OverlayVertex overlayVertex(uint vid [[vertex_id]]) {
    const float2 corners[3] = { {-1.0f, -1.0f}, {3.0f, -1.0f}, {-1.0f, 3.0f} };
    const float2 p = corners[vid];
    OverlayVertex v;
    v.position = float4(p, 0.0f, 1.0f);
    v.uv = float2((p.x + 1.0f) * 0.5f, 1.0f - (p.y + 1.0f) * 0.5f);
    return v;
}

fragment float4 overlayFragment(OverlayVertex v [[stage_in]], texture2d<float> overlayMap [[texture(0)]]) {
    constexpr sampler s(coord::normalized, address::clamp_to_edge, filter::linear);
    return overlayMap.sample(s, v.uv);
}
