#version 330 core
#ifdef BE_VULKAN
#include "frame.glsl"
#define viewport options.zw
#define LINK(i) layout(location=i)
#define VERTEX_INDEX gl_VertexIndex
#else
uniform vec2 viewport;
#define LINK(i)
#define VERTEX_INDEX gl_VertexID
#endif
layout(location=0) in vec4 rect;  // cx, cy, width, height in normalized screen units
layout(location=1) in vec4 style; // tile, RGB24, opacity, clockwise radians
LINK(0) out vec2 uv;
LINK(1) flat out ivec2 origin;
LINK(2) flat out int hdLayer;
LINK(3) flat out vec4 tint;
void main() {
    const vec2 corners[6] = vec2[6](
        vec2(0,0), vec2(1,0), vec2(1,1),
        vec2(0,0), vec2(1,1), vec2(0,1));
    vec2 corner = corners[VERTEX_INDEX];
    uv = vec2(rect.z < 0.0 ? 1.0 - corner.x : corner.x, corner.y);
    vec2 local = (corner - 0.5) * abs(rect.zw) * viewport;
    float s = sin(style.w), c = cos(style.w);
    vec2 pos = rect.xy + mat2(c, s, -s, c) * local / viewport;
#ifdef BE_VULKAN
    gl_Position = vec4(pos * 2.0 - 1.0, 0.0, 1.0);
#else
    gl_Position = vec4(pos * vec2(2.0,-2.0) + vec2(-1.0,1.0), 0.0, 1.0);
#endif
    int tile = int(style.x);
    // HD layer protocol: tile >= 4096 selects a full-resolution texture-array layer.
    hdLayer = tile >= 4096 ? tile - 4096 : -1;
    origin = ivec2(tile & 15, (tile >> 4) & 15) * 32;
    uint rgb = uint(style.y);
    tint = vec4(vec3(rgb >> 16u, (rgb >> 8u) & 255u, rgb & 255u) / 255.0, style.z);
}
