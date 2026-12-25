struct Camera {
    vp: mat4x4f,
    sun: vec4f,
    frame: vec4f, // ambient, inverse aspect, angle, signed asset RGB or -1
    lift: f32, // world-space Y, spin-enabled vertices only
    fit: f32, // portrait projects fit the arena horizontally
    poses: array<vec4f,17>, // 0: camera/score/flash/total; 1..16: offset/yaw
}
@group(0) @binding(0) var<uniform> camera: Camera;
@group(0) @binding(1) var detail: texture_2d_array<f32>;
@group(0) @binding(2) var tile: sampler;
struct VsmScene {
    right: vec4f,
    up: vec4f,
    forward: vec4f,
    near_far: vec4f, // near, far, unused, unused
}
@group(0) @binding(3) var<uniform> vsm_scene: VsmScene;
@group(0) @binding(4) var vsm_atlas: texture_depth_2d;
@group(0) @binding(5) var<storage, read> vsm_page_table: array<u32>;
struct GiParams {
    grid: vec4<u32>,
    bounds_min: vec4<f32>,
    bounds_max: vec4<f32>,
    sun: vec4<f32>,
    config: vec4<f32>,
}
struct GiProbe { radiance: vec4<f32>, dir: vec4<f32> }
@group(0) @binding(6) var<uniform> gi_params: GiParams;
@group(0) @binding(7) var<storage, read> gi_probes: array<GiProbe>;

fn gi_radiance(world: vec3<f32>) -> vec3<f32> {
    let span = gi_params.bounds_max.xyz - gi_params.bounds_min.xyz;
    let t = clamp((world - gi_params.bounds_min.xyz) / max(span, vec3<f32>(0.001)), vec3<f32>(0.0), vec3<f32>(1.0));
    let nx = gi_params.grid.x;
    let ny = gi_params.grid.y;
    let nz = gi_params.grid.z;
    let ix = u32(t.x * f32(nx - 1u));
    let iy = u32(t.y * f32(ny - 1u));
    let iz = u32(t.z * f32(nz - 1u));
    let p = gi_probes[ix + iy * nx + iz * nx * ny];
    return clamp(p.radiance.rgb, vec3<f32>(0.0), vec3<f32>(2.0));
}
const VSM_PAGE: i32 = 32;
const VSM_ATLAS: i32 = 64;

fn vsm_shadow(world: vec3f) -> f32 {
    let u = dot(world, vsm_scene.right.xyz) + 2.0;
    let v = dot(world, vsm_scene.up.xyz) + 2.0;
    let px = clamp(i32(floor(u * 0.5)), 0, 1);
    let py = clamp(i32(floor(v * 0.5)), 0, 1);
    let slot = vsm_page_table[4u + u32(px * 2 + py)];
    if (slot == 0xffffffffu) { return 1.0; }
    let lx = clamp(i32((u - f32(px) * 2.0) * 16.0), 0, VSM_PAGE - 1);
    let ly = clamp(i32((v - f32(py) * 2.0) * 16.0), 0, VSM_PAGE - 1);
    let ax = clamp(i32(slot % 2u) * VSM_PAGE + lx, 0, VSM_ATLAS - 1);
    let ay = clamp(i32(slot / 2u) * VSM_PAGE + ly, 0, VSM_ATLAS - 1);
    let vsmRef = (dot(world, vsm_scene.forward.xyz) - vsm_scene.near_far.x) /
        (vsm_scene.near_far.y - vsm_scene.near_far.x);
    let depth = textureLoad(vsm_atlas, vec2i(ax, ay), 0);
    return select(0.35, 1.0, vsmRef <= depth + 0.002);
}

struct Out {
    @builtin(position) position: vec4f,
    @location(0) color: vec3f,
    @location(1) uv: vec2f,
    @location(2) @interpolate(flat) layer: u32,
    @location(3) world: vec3f,
    @location(4) world_normal: vec3f,
}

fn yaw(v: vec3f, angle: f32) -> vec3f {
    let s = sin(angle);
    let c = cos(angle);
    return vec3f(c*v.x + s*v.z, v.y, c*v.z - s*v.x);
}

@vertex fn vertex(@location(0) position: vec3f, @location(1) normal: vec3f,
                  @location(2) color: f32, @location(3) pivot: vec3f,
                  @location(4) material: f32) -> Out {
    let actor = u32(material) >> 10u;
    let surface = u32(material) & 1023u;
    let bits = select(surface - 256u, surface * 7u, surface < 2u);
    let pose = select(vec4f(0), camera.poses[actor], actor > 0u);
    let angle = camera.frame.z * f32(bits & 1u) + pose.w;
    let p = yaw(position - pivot, angle) + pivot + vec3f(0, camera.lift * f32(bits & 1u), 0) + pose.xyz;
    let clip = camera.vp * vec4f(yaw(p, camera.poses[0].x), 1);
    // BlackEngine projects to [-w,w]. WebGPU's near plane is z=0.
    var result: Out;
    result.position = vec4f(vec2f(clip.x * camera.frame.y, clip.y) * camera.fit, (clip.z + clip.w) * 0.5, clip.w);
    if (pose.w == 100.0) { result.position = vec4f(2, 2, 2, 1); }

    let tint = camera.frame.w;
    let rgb = u32(select(color, tint, (bits & 2u) != 0u && tint >= 0));
    let base = vec3f(vec3u(rgb >> 16u, (rgb >> 8u) & 255u, rgb & 255u)) / 255.0;
    let diffuse = max(0.0, dot(yaw(normal, angle), -camera.sun.xyz));
    result.color = base * clamp(camera.frame.x + diffuse * camera.sun.w, 0.0, 1.0);
    // Planar projection precedes the animation so the detail stays on the object.
    let local = position - pivot;
    let a = abs(normal);
    if (a.x >= a.y && a.x >= a.z) { result.uv = local.zy; }
    else if (a.y >= a.z) { result.uv = local.xz; }
    else { result.uv = local.xy; }
    result.layer = bits >> 2u;
    result.world = yaw(p, camera.poses[0].x);
    result.world_normal = yaw(normal, angle);
    return result;
}

@fragment fn fragment(v: Out) -> @location(0) vec4f {
    if (v.layer > 0u && v.layer <= textureNumLayers(detail)) {
        let texel = textureSampleLevel(detail, tile, v.uv, i32(v.layer) - 1, 0);
        return vec4f(v.color * mix(vec3f(1), texel.rgb, texel.a) * vsm_shadow(v.world + v.world_normal * 0.035), 1);
    }
    return vec4f(v.color * vsm_shadow(v.world), 1.0);
}
