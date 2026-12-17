#version 300 es
precision highp float;
precision highp int;
precision highp sampler2DArray;
uniform sampler2DArray detailMap;
in vec3 color;
in vec2 detailUV;
flat in int detailLayer;
out vec4 rgba;
void main() {
    vec3 lit = color;
    if (detailLayer > 0 && detailLayer <= textureSize(detailMap, 0).z) {
        vec4 texel = texture(detailMap, vec3(detailUV, float(detailLayer - 1)));
        lit *= mix(vec3(1.0), texel.rgb, texel.a);
    }
    rgba = vec4(lit, 1.0);
}
