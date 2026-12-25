// Deferred cluster visibility buffer: rasterize visible clusters into an
// r32uint cluster-id buffer + depth32float, then resolve deferred shading and
// build an 8x8 tile visibility mask for occlusion feedback.
struct RenderCamera {
    vp: mat4x4f,
};
@group(0) @binding(0) var<uniform> renderCamera: RenderCamera;
@group(0) @binding(1) var<storage, read> visibleIds: array<u32>;

struct VbOut {
    @builtin(position) position: vec4f,
    @location(0) @interpolate(flat) clusterId: u32,
};

@vertex
fn vb_vertex(@location(0) position: vec3f, @builtin(instance_index) inst: u32) -> VbOut {
    let id = select(0u, visibleIds[inst], inst < arrayLength(&visibleIds));
    var out: VbOut;
    out.position = renderCamera.vp * vec4f(position, 1.0);
    out.clusterId = id;
    return out;
}

@fragment
fn vb_fragment(input: VbOut) -> @location(0) u32 {
    return input.clusterId + 1u;
}

struct ResolveOut {
    @builtin(position) position: vec4f,
    @location(0) uv: vec2f,
};

@vertex
fn resolve_vertex(@builtin(vertex_index) vi: u32) -> ResolveOut {
    var p = array<vec2f, 3>(vec2f(-1.0, -1.0), vec2f(3.0, -1.0), vec2f(-1.0, 3.0));
    var out: ResolveOut;
    out.position = vec4f(p[vi], 0.0, 1.0);
    out.uv = vec2f((p[vi].x + 1.0) * 0.5, (1.0 - p[vi].y) * 0.5);
    return out;
}

@group(0) @binding(0) var visTexture: texture_2d<u32>;
@group(0) @binding(1) var depthTexture: texture_depth_2d;

@fragment
fn resolve_fragment(input: ResolveOut) -> @location(0) vec4f {
    let dims = textureDimensions(visTexture);
    let px = vec2i(clamp(vec2i(input.uv * vec2f(dims)), vec2i(0), vec2i(dims) - vec2i(1)));
    let id = textureLoad(visTexture, px, 0).r;
    if (id == 0u) {
        discard;
    }
    let depth = textureLoad(depthTexture, px, 0);
    let shade = clamp(1.0 - depth * 0.35, 0.55, 1.0);
    let hue = f32((id - 1u) % 8u) / 8.0;
    let rgb = vec3f(0.35 + 0.45 * hue, 0.45 + 0.35 * (1.0 - hue), 0.85 - 0.35 * hue) * shade;
    return vec4f(rgb, 1.0);
}

struct MaskParams {
    tiles: vec2<u32>,
    size: vec2<u32>,
};
@group(0) @binding(0) var<uniform> maskParams: MaskParams;
@group(0) @binding(1) var maskVis: texture_2d<u32>;
@group(0) @binding(2) var<storage, read_write> tileMask: array<atomic<u32>>;

@compute @workgroup_size(64)
fn mask(@builtin(global_invocation_id) gid: vec3<u32>) {
    let tile = gid.x;
    let tilesX = maskParams.tiles.x;
    if (tile >= tilesX * maskParams.tiles.y) { return; }
    let tx = tile % tilesX;
    let ty = tile / tilesX;
    var count: u32 = 0u;
    for (var y: u32 = 0u; y < 8u; y = y + 1u) {
        for (var x: u32 = 0u; x < 8u; x = x + 1u) {
            let px = vec2i(i32(tx * 8u + x), i32(ty * 8u + y));
            if (px.x < i32(maskParams.size.x) && px.y < i32(maskParams.size.y)) {
                if (textureLoad(maskVis, px, 0).r != 0u) { count = count + 1u; }
            }
        }
    }
    atomicStore(&tileMask[tile], count);
}
