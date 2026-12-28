#version 120
#define float2 vec2
#define int2 vec2
#define float3 vec3
#define float4 vec4
uniform sampler2D sourceColor;
uniform vec4 extent;
vec4 readColor(vec2 pixel) { return texture2D(sourceColor,(pixel+0.5)/extent.xy); }
// POST_EFFECT
void main() { gl_FragColor=applyVolume(floor(gl_FragCoord.xy),extent.xy); }
