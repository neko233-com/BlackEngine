// Compute ray-traced irradiance probe cache (Lumen-class diffuse GI).
// Deterministic Fibonacci rays + Moeller-Trumbore triangle intersection against
// the baked scene soup; no wall clock, no randomness, no CPU readback in-frame.
struct GiParams {
    grid: vec4<u32>,       // nx, ny, nz, triangleCount
    bounds_min: vec4<f32>,
    bounds_max: vec4<f32>,
    sun: vec4<f32>,        // toward light xyz, intensity w
    config: vec4<f32>,     // rayCount, bounceGain, skyR, skyB
};

struct GiTri {
    a: vec4<f32>,
    b: vec4<f32>,
    c: vec4<f32>,
    albedo: vec4<f32>,
};

struct Probe {
    radiance: vec4<f32>,
    dir: vec4<f32>,
};

@group(0) @binding(0) var<uniform> params: GiParams;
@group(0) @binding(1) var<storage, read> tris: array<GiTri>;
@group(0) @binding(2) var<storage, read_write> probes: array<Probe>;

const PI: f32 = 3.14159265359;

fn rayTriangle(origin: vec3<f32>, dir: vec3<f32>, t: GiTri) -> f32 {
    let e1 = t.b.xyz - t.a.xyz;
    let e2 = t.c.xyz - t.a.xyz;
    let h = cross(dir, e2);
    let det = dot(e1, h);
    if (abs(det) < 0.000001) { return -1.0; }
    let inv = 1.0 / det;
    let s = origin - t.a.xyz;
    let u = dot(s, h) * inv;
    if (u < 0.0 || u > 1.0) { return -1.0; }
    let q = cross(s, e1);
    let v = dot(dir, q) * inv;
    if (v < 0.0 || u + v > 1.0) { return -1.0; }
    let dist = dot(e2, q) * inv;
    if (dist <= 0.0005) { return -1.0; }
    return dist;
}

fn fibonacciDir(i: u32, n: u32) -> vec3<f32> {
    let fi = f32(i) + 0.5;
    let y = 1.0 - 2.0 * fi / f32(n);
    let r = sqrt(max(0.0, 1.0 - y * y));
    let phi = 6.28318530718 * fi * 0.61803398875;
    return vec3<f32>(cos(phi) * r, y, sin(phi) * r);
}

@compute @workgroup_size(64)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let nx = params.grid.x;
    let ny = params.grid.y;
    let nz = params.grid.z;
    let count = nx * ny * nz;
    let index = gid.x;
    if (index >= count) { return; }

    let ix = index % nx;
    let iy = (index / nx) % ny;
    let iz = index / (nx * ny);
    let span = params.bounds_max.xyz - params.bounds_min.xyz;
    let cell = span / vec3<f32>(f32(max(1u, nx - 1u)), f32(max(1u, ny - 1u)), f32(max(1u, nz - 1u)));
    let origin = params.bounds_min.xyz + vec3<f32>(f32(ix), f32(iy), f32(iz)) * cell;

    let rays = u32(max(1.0, params.config.x));
    let triCount = params.grid.w;
    var accum = vec3<f32>(0.0);
    var i: u32 = 0u;
    while (i < rays) {
        let dir = fibonacciDir(i, rays);
        var nearest = 1.0e9;
        var hitAlbedo = vec3<f32>(0.0);
        var hitNormal = vec3<f32>(0.0, 1.0, 0.0);
        var j: u32 = 0u;
        while (j < triCount) {
            let tri = tris[j];
            let dist = rayTriangle(origin, dir, tri);
            if (dist > 0.0 && dist < nearest) {
                nearest = dist;
                hitAlbedo = tri.albedo.rgb;
                hitNormal = normalize(cross(tri.b.xyz - tri.a.xyz, tri.c.xyz - tri.a.xyz) + vec3<f32>(0.000001));
            }
            j += 1u;
        }
        if (nearest < 1.0e8) {
            let ndl = max(0.0, dot(hitNormal, params.sun.xyz));
            let sunRadiance = hitAlbedo * (0.12 + ndl * params.sun.w) * params.config.y;
            accum += sunRadiance;
        } else {
            let sky = vec3<f32>(params.config.z, params.config.z * 1.15, params.config.w);
            let sunDisk = max(0.0, dot(dir, params.sun.xyz));
            accum += sky + vec3<f32>(1.0, 0.93, 0.82) * pow(sunDisk, 16.0) * params.sun.w * 0.25;
        }
        i += 1u;
    }
    probes[index].radiance = vec4<f32>(accum / f32(rays), 1.0);
    probes[index].dir = vec4<f32>(origin, 1.0);
}
