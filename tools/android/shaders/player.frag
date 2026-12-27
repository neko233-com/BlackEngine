#version 330 core
#ifdef BE_VULKAN
#define LINK(i) layout(location=i)
layout(set=0, binding=1) uniform sampler2DArray detailMap;
#else
#define LINK(i)
uniform sampler2DArray detailMap;
#endif
LINK(0) in vec3 color;
LINK(1) in vec2 detailUV;
LINK(2) flat in int detailLayer;
layout(location=0) out vec4 rgba;
void main() {
    vec3 lit = color;
    if (detailLayer > 0 && detailLayer <= textureSize(detailMap, 0).z) {
        vec4 texel = texture(detailMap, vec3(detailUV, float(detailLayer - 1)));
        lit *= mix(vec3(1.0), texel.rgb, texel.a);
    }
    rgba = vec4(lit, 1.0);
}
