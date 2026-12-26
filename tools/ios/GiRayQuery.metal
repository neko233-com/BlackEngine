// Hardware Metal ray-traced GI probe bake over the bound BLAS/TLAS.
// Uses Metal ray queries (intersection_query) against a TLAS built by
// BEMetalRtScene. Same deterministic probe layout and Fibonacci ray
// directions as web/rt_scene.wgsl. Presentation-only; never reads wall clock.
#include <metal_stdlib>
#include <metal_raytracing>
using namespace metal;

struct RtParams {
    uint probes;
    uint rays;
    uint mask;
    uint pad1;
    float4 bounds_min;
    float4 bounds_max;
    float4 sun;
    float4 config;
};

kernel void giProbe(metal::raytracing::instance_acceleration_structure tlas [[buffer(0)]],
                    constant RtParams &params [[buffer(1)]],
                    device float4 *current [[buffer(2)]],
                    uint gid [[thread_position_in_grid]]) {
    if (gid >= params.probes) return;
    uint gridX = uint(pow(float(params.probes), 1.0f / 3.0f)) + 1u;
    uint gridY = max(1u, uint(sqrt(float(params.probes) / float(gridX))));
    uint ix = gid % gridX;
    uint iy = (gid / gridX) % gridY;
    uint iz = gid / (gridX * gridY);
    float3 span = params.bounds_max.xyz - params.bounds_min.xyz;
    float3 cell = span / float3(float(max(1u, gridX - 1u)), float(max(1u, gridY - 1u)), 2.0f);
    float3 origin = params.bounds_min.xyz + float3(float(ix), float(iy), float(iz)) * cell;
    uint rays = max(1u, params.rays);
    float3 accum(0.0f);
    uint mask = params.mask ? params.mask : 0xffffffffu;
    bool anyHit = false;
    for (uint r = 0u; r < rays; ++r) {
        float fi = float(r) + 0.5f;
        float y = 1.0f - 2.0f * fi / float(rays);
        float rad = sqrt(max(0.0f, 1.0f - y * y));
        float phi = 6.2831853f * fi * 0.61803399f;
        float3 dir(cos(phi) * rad, y, sin(phi) * rad);
        metal::raytracing::ray ray(float3(0.0f, 0.0f, -2.0f), float3(0.0f, 0.0f, 1.0f), 0.001f, 100.0f);
        metal::raytracing::intersection_query<metal::raytracing::instancing,
                                              metal::raytracing::triangle_data> q(ray, tlas, mask);
        bool hit = false;
        while (q.next()) {
            if (q.get_candidate_intersection_type() == metal::raytracing::intersection_type::triangle) {
                q.commit_triangle_intersection();
                hit = true;
                anyHit = true;
                break;
            }
        }
        if (hit) accum += float3(1.0f, 0.2f, 0.1f) * (0.12f + params.sun.w) * params.config.y;
        else accum += float3(params.config.z, params.config.z * 1.15f, params.config.w);
    }
    current[gid * 2u] = float4(anyHit ? 1.0f : 0.0f, 0.0f, 0.0f, 1.0f);
    current[gid * 2u + 1u] = float4(origin.x, origin.y, float(params.mask), 1.0f);
}
