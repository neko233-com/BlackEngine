#version 300 es
precision highp float;
precision highp int;
uniform highp sampler2DArray detailMap;
uniform highp sampler2DArray hdMap;
in vec2 uv;
flat in ivec2 origin;
flat in int hdLayer;
flat in vec4 tint;
out vec4 rgba;
void main() {
    if (hdLayer >= 0) {
        // Full-resolution anime art layer (bilinear filtered, straight alpha).
        rgba = texture(hdMap, vec3(uv, float(hdLayer))) * tint;
        return;
    }
    // Match the other sprite backends at exact texel boundaries.
    ivec2 texel = origin + clamp(ivec2(floor(uv * 32.0 + 1.0/8192.0)), ivec2(0), ivec2(31));
    rgba = texelFetch(detailMap, ivec3(texel, 0), 0) * tint;
}
