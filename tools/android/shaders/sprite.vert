#version 300 es
precision highp float;
precision highp int;
layout(location=0) in vec4 rect;  // cx, cy, width, height in normalized screen units
layout(location=1) in vec4 style; // tile, RGB24, opacity, clockwise radians
uniform vec2 viewport;
out vec2 uv;
flat out ivec2 origin;
flat out int hdLayer;
flat out vec4 tint;
void main() {
    const vec2 corners[6] = vec2[6](
        vec2(0,0), vec2(1,0), vec2(1,1),
        vec2(0,0), vec2(1,1), vec2(0,1));
    vec2 corner = corners[gl_VertexID];
    uv = vec2(rect.z < 0.0 ? 1.0 - corner.x : corner.x, corner.y);
    vec2 local = (corner - 0.5) * abs(rect.zw) * viewport;
    float s = sin(style.w), c = cos(style.w);
    vec2 pos = rect.xy + mat2(c, s, -s, c) * local / viewport;
    gl_Position = vec4(pos * vec2(2.0,-2.0) + vec2(-1.0,1.0), 0.0, 1.0);
    int tile = int(style.x);
    // HD layer protocol: tile >= 4096 selects a full-resolution texture-array layer.
    hdLayer = tile >= 4096 ? tile - 4096 : -1;
    origin = ivec2(tile & 15, (tile >> 4) & 15) * 32;
    uint rgb = uint(style.y);
    tint = vec4(vec3(rgb >> 16u, (rgb >> 8u) & 255u, rgb & 255u) / 255.0, style.z);
}
