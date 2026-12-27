#version 330 core
#ifdef BE_VULKAN
#define LINK(i) layout(location=i)
layout(set=0, binding=1) uniform sampler2DArray detailMap;
#define hdMap detailMap
#else
#define LINK(i)
uniform sampler2DArray detailMap;
uniform sampler2DArray hdMap;
#endif
LINK(0) in vec2 uv;
LINK(1) flat in ivec2 origin;
LINK(2) flat in int hdLayer;
LINK(3) flat in vec4 tint;
layout(location=0) out vec4 rgba;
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
