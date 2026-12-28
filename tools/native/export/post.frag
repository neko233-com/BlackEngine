#version 450
#define float4 vec4
#define float3 vec3
#define float2 vec2
#define int2 ivec2
layout(set=0, binding=1) uniform sampler2D sourceColor;
layout(location=0) out vec4 resultColor;
// Vulkan fragment coordinates and the offscreen image both start at top left.
vec4 readColor(ivec2 p) { return texelFetch(sourceColor,p,0); }
#define POST_BRIGHTNESS (@POST_BRIGHTNESS@)
#define POST_CONTRAST (@POST_CONTRAST@)
#define POST_SATURATION (@POST_SATURATION@)
#define POST_VIGNETTE_STRENGTH (@POST_VIGNETTE_STRENGTH@)
#define POST_VIGNETTE_RADIUS (@POST_VIGNETTE_RADIUS@)
#define POST_BLOOM_THRESHOLD (@POST_BLOOM_THRESHOLD@)
#define POST_BLOOM_STRENGTH (@POST_BLOOM_STRENGTH@)
#define POST_TONEMAP (@POST_TONEMAP@)
float luminance(float3 rgb) {
    return dot(rgb,float3(54.0,183.0,19.0)) / 256.0;
}
float4 applyVolume(int2 p,int2 size) {
    float4 src = readColor(p);
    float3 rgb = floor(src.rgb * 255.0 + 0.5);
#if POST_BLOOM_STRENGTH > 0
    // Two 3x3 box filters folded into one separable tent footprint.
    float3 glow = float3(0.0,0.0,0.0);
    for (int y=-2;y<=2;y++) {
        for (int x=-2;x<=2;x++) {
            int2 q = clamp(p+int2(x,y),int2(0,0),size-int2(1,1));
            float3 texel = floor(readColor(q).rgb * 255.0 + 0.5);
            float weight = float((3-abs(x))*(3-abs(y)));
            if (luminance(texel)>float(POST_BLOOM_THRESHOLD)) glow += weight * texel;
        }
    }
    rgb = min(rgb+glow*(float(POST_BLOOM_STRENGTH)/(81.0*256.0)),255.0);
#endif
#if POST_TONEMAP
    rgb = (rgb*255.0)/(rgb+255.0);
#endif
    rgb = clamp((rgb-128.0)*(float(POST_CONTRAST)/256.0)+128.0+float(POST_BRIGHTNESS),0.0,255.0);
    float gray = luminance(rgb);
    rgb = gray + (rgb-gray)*(float(POST_SATURATION)/256.0);
#if POST_VIGNETTE_STRENGTH > 0 && POST_VIGNETTE_RADIUS < 256
    float2 wh = float2(size);
    float2 d = float2(p)*2.0 + 1.0 - wh;
    float distance2 = dot(d,d)/dot(wh,wh);
    float radius = float(POST_VIGNETTE_RADIUS)/256.0;
    float fade = clamp((distance2-radius*radius)/(1.0-radius*radius),0.0,1.0);
    rgb *= 1.0 - fade*(float(POST_VIGNETTE_STRENGTH)/256.0);
#endif
    return float4(rgb/255.0,src.a);
}
void main() {
    resultColor=applyVolume(ivec2(gl_FragCoord.xy),textureSize(sourceColor,0));
}
