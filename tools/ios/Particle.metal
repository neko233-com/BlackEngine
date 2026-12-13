#include <metal_stdlib>
using namespace metal;

// The shared Wang bridge projects the centers and sorts the world batch.
// Both spaces use the same two float4s; no further aspect or camera correction.
struct ParticleInstance { float4 center; float4 style; };
struct ParticleVertex {
    float4 position [[position]];
    float2 corner;
    float4 tint [[flat]];
};

vertex ParticleVertex particleVertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                                     device const ParticleInstance *batch [[buffer(0)]]) {
    const float2 corners[6] = { {-1,-1}, {1,-1}, {1,1}, {-1,-1}, {1,1}, {-1,1} };
    const ParticleInstance p = batch[iid];
    const float2 corner = corners[vid];
    float4 clip = p.center;
    clip.xy += corner * p.style.xy;
    clip.z = (clip.z + clip.w) * 0.5f;
    const uint rgb = uint(p.style.z);
    const float3 color = float3(rgb >> 16, (rgb >> 8) & 255u, rgb & 255u) / 255.0f;
    return ParticleVertex{clip, corner, float4(color, p.style.w)};
}

fragment float4 particleFragment(ParticleVertex v [[stage_in]]) {
    float falloff = max(0.0f, 1.0f - dot(v.corner, v.corner));
    return float4(v.tint.rgb, v.tint.a * falloff);
}
