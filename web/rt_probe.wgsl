// BVH-accelerated compute ray-traced GI probe bake (BE-NATIVE-GPU/1 parity).
struct RtParams {
    probes: u32,
    rays: u32,
    pad0: u32,
    pad1: u32,
    bounds_min: vec4<f32>,
    bounds_max: vec4<f32>,
    sun: vec4<f32>,
    config: vec4<f32>,
};
struct RtNode {
    min_v: vec4<f32>,
    max_v: vec4<f32>,
    left: u32,
    right: u32,
    first_tri: u32,
    count: u32,
};
struct RtTri {
    a: vec4<f32>,
    b: vec4<f32>,
    c: vec4<f32>,
    albedo: vec4<f32>,
};
struct Probe {
    radiance: vec4<f32>,
    dir: vec4<f32>,
};

@group(0) @binding(0) var<uniform> params: RtParams;
@group(0) @binding(1) var<storage, read> nodes: array<RtNode>;
@group(0) @binding(2) var<storage, read> indices: array<u32>;
@group(0) @binding(3) var<storage, read> tris: array<RtTri>;
@group(0) @binding(4) var<storage, read_write> current: array<Probe>;

fn hitAabb(origin: vec3<f32>, invDir: vec3<f32>, node: RtNode, limit: f32) -> bool {
    let t0 = (node.min_v.xyz - origin) * invDir;
    let t1 = (node.max_v.xyz - origin) * invDir;
    let lo = min(t0, t1);
    let hi = max(t0, t1);
    let tmin = max(max(lo.x, lo.y), max(lo.z, 0.0));
    let tmax = min(min(hi.x, hi.y), min(hi.z, limit));
    return tmin <= tmax;
}

fn hitTri(origin: vec3<f32>, dir: vec3<f32>, t: RtTri, limit: f32) -> f32 {
    let e1 = t.b.xyz - t.a.xyz;
    let e2 = t.c.xyz - t.a.xyz;
    let h = cross(dir, e2);
    let det = dot(e1, h);
    if (abs(det) < 0.000001) { return -1.0; }
    let inv = 1.0 / det;
    let s = origin - t.a.xyz;
    let u = dot(s, h) * inv;
    if (u < 0.0 || u > 1.0) { return -1.0; }
    let v = dot(dir, cross(s, e1)) * inv;
    if (v < 0.0 || u + v > 1.0) { return -1.0; }
    let dist = dot(e2, cross(s, e1)) * inv;
    if (dist <= 0.0005 || dist >= limit) { return -1.0; }
    return dist;
}

@compute @workgroup_size(64)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let index = gid.x;
    if (index >= params.probes) { return; }
    let gridX = u32(pow(f32(params.probes), 1.0 / 3.0)) + 1u;
    let gridY = max(1u, u32(sqrt(f32(params.probes) / f32(gridX))));
    let ix = index % gridX;
    let iy = (index / gridX) % gridY;
    let iz = index / (gridX * gridY);
    let span = params.bounds_max.xyz - params.bounds_min.xyz;
    let cell = span / vec3<f32>(f32(max(1u, gridX - 1u)), f32(max(1u, gridY - 1u)), 2.0);
    let origin = params.bounds_min.xyz + vec3<f32>(f32(ix), f32(iy), f32(iz)) * cell;

    let rays = max(1u, params.rays);
    var accum = vec3<f32>(0.0);
    for (var r: u32 = 0u; r < rays; r = r + 1u) {
        let fi = f32(r) + 0.5;
        let y = 1.0 - 2.0 * fi / f32(rays);
        let rad = sqrt(max(0.0, 1.0 - y * y));
        let phi = 6.2831853 * fi * 0.61803399;
        let dir = vec3<f32>(cos(phi) * rad, y, sin(phi) * rad);
        let invDir = 1.0 / (dir + vec3<f32>(1.0e-7));
        var stack: array<u32, 24>;
        var sp: i32 = 0;
        stack[0] = 0u; sp = 1;
        var nearest = 1.0e8;
        var hitAlbedo = vec3<f32>(0.0);
        while (sp > 0) {
            sp -= 1;
            let n = nodes[stack[sp]];
            if (!hitAabb(origin, invDir, n, nearest)) { continue; }
            if (n.count > 0u) {
                for (var k: u32 = 0u; k < n.count; k = k + 1u) {
                    let tri = tris[indices[n.first_tri + k]];
                    let dist = hitTri(origin, dir, tri, nearest);
                    if (dist > 0.0) { nearest = dist; hitAlbedo = tri.albedo.rgb; }
                }
            } else {
                if (n.left != 0xffffffffu && sp < 23) { stack[sp] = n.left; sp += 1; }
                if (n.right != 0xffffffffu && sp < 23) { stack[sp] = n.right; sp += 1; }
            }
        }
        if (nearest < 1.0e8) {
            accum += hitAlbedo * (0.12 + params.sun.w) * params.config.y;
        } else {
            accum += vec3<f32>(params.config.z, params.config.z * 1.15, params.config.w);
        }
    }
    current[index].radiance = vec4<f32>(accum / f32(rays), 1.0);
    current[index].dir = vec4<f32>(origin, 1.0);
}
