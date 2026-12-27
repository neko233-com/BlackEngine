#version 330 core
#ifdef BE_VULKAN
#include "frame.glsl"
#define lift options.x
#define gameFit options.y
#define LINK(i) layout(location=i)
#else
#define LINK(i)
uniform mat4 vp;
uniform float lift;
uniform float gameFit;
uniform vec4 poses[17];
uniform vec4 sun;
uniform vec4 frame;
#endif
layout(location=0) in vec3 position;
layout(location=1) in vec3 normal;
layout(location=2) in float albedo;
layout(location=3) in vec3 pivot;
layout(location=4) in float bindingCode;
LINK(0) out vec3 color;
LINK(1) out vec2 detailUV;
LINK(2) flat out int detailLayer;
vec3 yaw(vec3 v, float a) {
    float s = sin(a), c = cos(a);
    return vec3(c*v.x + s*v.z, v.y, c*v.z - s*v.x);
}
void main() {
    // Local, unanimated planar mapping. Dominant-axis ties prefer X, then Y.
    vec3 local = position - pivot;
    vec3 axis = abs(normal);
    detailUV = axis.x >= max(axis.y, axis.z) ? local.zy :
               (axis.y >= axis.z ? local.xz : local.xy);
    int raw = int(bindingCode);
    int actor = raw >> 10;
    int code = raw & 1023;
    vec4 pose = actor == 0 ? vec4(0.0) : poses[actor];
    // Legacy codes 0 and 1 encode the two original materials.
    int flags = code == 0 ? 0 : (code == 1 ? 7 : code - 256);
    detailLayer = flags >> 2;
    float angle = ((flags & 1) != 0 ? frame.z : 0.0) + pose.w;
    vec3 world = yaw(local, angle) + pivot;
    if ((flags & 1) != 0) world.y += lift;
    world += pose.xyz;
    if (poses[0].x != 0.0) world = yaw(world, poses[0].x);
    gl_Position = pose.w == 100.0 ? vec4(2.0, 2.0, 2.0, 1.0) : vp * vec4(world, 1.0);
    gl_Position.x *= frame.y;
    if (gameFit > 0.0) gl_Position.xy *= gameFit;
#ifdef BE_VULKAN
    // Positive-height viewport, matching the original [-w,w] camera matrix.
    gl_Position.y = -gl_Position.y;
    gl_Position.z = (gl_Position.z + gl_Position.w) * 0.5;
#endif
    uint rgb = uint((flags & 2) != 0 && frame.w >= 0.0 ? frame.w : albedo);
    vec3 base = vec3(rgb >> 16u, (rgb >> 8u) & 255u, rgb & 255u) / 255.0;
    float diffuse = max(0.0, dot(yaw(normal, angle), -sun.xyz));
    vec3 indirect = vec3(0.0);
#ifdef BE_VULKAN
    uint probe = uint(bounce.x);
    indirect = vec3(probe >> 16u, (probe >> 8u) & 255u, probe & 255u) * (0.125 / 255.0);
#endif
    color = base * clamp(frame.x + diffuse * sun.w + indirect, 0.0, 1.0);
}
