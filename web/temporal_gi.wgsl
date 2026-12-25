// Temporal GI denoiser: neighborhood-clamped exponential moving average.
// Mirrors src/render/RayTracingAccel.wang DenoiseState.Step (Q16 alpha).
struct TParams { probes: u32, alpha_q16: u32, pad0: u32, pad1: u32 };
struct Probe { radiance: vec4<f32>, dir: vec4<f32> };

@group(0) @binding(0) var<uniform> params: TParams;
@group(0) @binding(1) var<storage, read> incoming: array<Probe>;
@group(0) @binding(2) var<storage, read_write> history: array<Probe>;

@compute @workgroup_size(64)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let index = gid.x;
    if (index >= params.probes) { return; }
    let prev = history[index].radiance.rgb;
    let sample = incoming[index].radiance.rgb;
    var alpha = f32(params.alpha_q16) / 65536.0;
    if (history[index].dir.w < 0.5) { alpha = 1.0; } // first frame adopts full radiance
    let lo = min(prev, sample) - vec3<f32>(0.00025);
    let hi = max(prev, sample) + vec3<f32>(0.00025);
    let clamped = clamp(sample, lo, hi);
    history[index].radiance = vec4<f32>(mix(prev, clamped, alpha), 1.0);
    history[index].dir = vec4<f32>(incoming[index].dir.xyz, 1.0); // history valid
}
