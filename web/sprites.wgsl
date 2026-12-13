// Ordered, straight-alpha quads. All atlas IDs, placements, animation,
// tint and HUD primitives are emitted by the project, not the host.
@group(0) @binding(0) var<uniform> viewport: vec2f;
@group(0) @binding(1) var atlas: texture_2d<f32>;

struct Sprite {
  @builtin(position) position: vec4f,
  @location(0) uv: vec2f,
  @location(1) @interpolate(flat) origin: vec2i,
  @location(2) @interpolate(flat) tint: vec4f,
}

@vertex fn vertex(@builtin(vertex_index) index: u32,
                  @location(0) rect: vec4f,
                  @location(1) style: vec4f) -> Sprite {
  let uv = array(vec2f(0,0),vec2f(1,0),vec2f(0,1),
                 vec2f(0,1),vec2f(1,0),vec2f(1,1))[index];
  let delta = (uv-0.5) * abs(rect.zw) * viewport;
  let c = cos(style.w);
  let s = sin(style.w);
  let center = rect.xy + mat2x2f(c,s,-s,c)*delta / viewport;
  let tile = i32(style.x);
  let rgb = u32(style.y);
  var out: Sprite;
  out.position = vec4f(center*vec2f(2,-2)+vec2f(-1,1),0,1);
  out.uv = vec2f(select(uv.x,1.0-uv.x,rect.z<0.0),uv.y);
  out.origin = vec2i(tile%16,tile/16)*32;
  out.tint = vec4f(vec3f(f32(rgb>>16u),f32((rgb>>8u)&255u),f32(rgb&255u))/255.0, style.z);
  return out;
}

@fragment fn fragment(in: Sprite) -> @location(0) vec4f {
  let p = clamp(vec2i(floor(in.uv*32.0+vec2f(1.0/8192.0))),vec2i(0),vec2i(31));
  return textureLoad(atlas,in.origin+p,0) * in.tint;
}
