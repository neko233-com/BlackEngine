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

struct Out {
    @builtin(position) position: vec4f,
    @location(0) color: vec3f,
    @location(1) uv: vec2f,
    @location(2) @interpolate(flat) layer: u32,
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
    return result;
}

@fragment fn fragment(v: Out) -> @location(0) vec4f {
    if (v.layer > 0u && v.layer <= textureNumLayers(detail)) {
        let texel = textureSampleLevel(detail, tile, v.uv, i32(v.layer) - 1, 0);
        return vec4f(v.color * mix(vec3f(1), texel.rgb, texel.a), 1);
    }
    return vec4f(v.color, 1.0);
}
