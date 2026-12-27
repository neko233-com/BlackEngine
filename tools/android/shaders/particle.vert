#version 450
layout(location=0) in vec4 centerClip;
layout(location=1) in vec4 style; // clip half extents, RGB24, opacity
layout(location=0) out vec2 corner;
layout(location=1) flat out vec4 tint;
void main() {
    // Four vertices per instance, triangle strip. Both canvas and world
    // emitters produce the same homogeneous clip space as the scene.
    corner = vec2(gl_VertexIndex & 1, gl_VertexIndex >> 1) * 2.0 - 1.0;
    gl_Position = centerClip + vec4(corner * style.xy, 0.0, 0.0);
    gl_Position.y = -gl_Position.y;
    gl_Position.z = (gl_Position.z + gl_Position.w) * 0.5;
    uint rgb = uint(style.z);
    tint = vec4(vec3(rgb >> 16u, (rgb >> 8u) & 255u, rgb & 255u) / 255.0, style.w);
}
