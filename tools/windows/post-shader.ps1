# Shared desktop/mobile LDR grading math. Only validated integral constants reach the compilers.
param([Parameter(Mandatory)][Collections.IDictionary]$Volume,
      [Parameter(Mandatory)][ValidateSet('wgl','d3d12','vulkan','effect')][string]$Backend)
$ErrorActionPreference='Stop'
$defines=foreach ($key in 'brightness','contrast','saturation','vignette_strength','vignette_radius','bloom_threshold','bloom_strength','tonemap') {
    '#define POST_'+$key.ToUpperInvariant()+' ('+([int]$Volume[$key]).ToString([Globalization.CultureInfo]::InvariantCulture)+')'
}
$effect=($defines -join [char]10)+[char]10+@'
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
'@
if ($Backend -eq 'effect') { return $effect }
if ($Backend -eq 'vulkan') {
    $vertex=@'
#version 450
void main() {
    gl_Position=vec4(gl_VertexIndex==1 ? 3.0 : -1.0,gl_VertexIndex==2 ? 3.0 : -1.0,0.0,1.0);
}
'@
    $prefix=@'
#version 450
#define float4 vec4
#define float3 vec3
#define float2 vec2
#define int2 ivec2
layout(set=0, binding=1) uniform sampler2D sourceColor;
layout(location=0) out vec4 resultColor;
// Vulkan fragment coordinates and the offscreen image both start at top left.
vec4 readColor(ivec2 p) { return texelFetch(sourceColor,p,0); }
'@
    $suffix=@'
void main() {
    resultColor=applyVolume(ivec2(gl_FragCoord.xy),textureSize(sourceColor,0));
}
'@
    return @{Vertex=$vertex; Fragment=(@($prefix,$effect,$suffix) -join [char]10)}
}
if ($Backend -eq 'd3d12') {
    $prefix=@'
Texture2D<float4> sourceColor : register(t0);
float4 readColor(int2 p) { return sourceColor.Load(int3(p,0)); }
float4 VSMain(uint id : SV_VertexID) : SV_Position {
    return float4(id==1 ? 3.0 : -1.0, id==2 ? 3.0 : -1.0, 0.0, 1.0);
}
'@
    $suffix=@'
float4 PSMain(float4 pos : SV_Position) : SV_Target {
    uint width,height;
    sourceColor.GetDimensions(width,height);
    return applyVolume(int2(pos.xy),int2(width,height));
}
'@
} else {
    $prefix=@'
static const char* bePostVertex=R"post(#version 330 core
void main() {
    gl_Position=vec4(gl_VertexID==1 ? 3.0 : -1.0,gl_VertexID==2 ? 3.0 : -1.0,0.0,1.0);
}
)post";
static const char* bePostFragment=R"post(#version 330 core
#define float4 vec4
#define float3 vec3
#define float2 vec2
#define int2 ivec2
uniform sampler2D sourceColor;
out vec4 resultColor;
vec4 readColor(ivec2 p) { return texelFetch(sourceColor,p,0); }
'@
    $suffix=@'
void main() {
    resultColor=applyVolume(ivec2(gl_FragCoord.xy),textureSize(sourceColor,0));
}
)post";
'@
}
@($prefix,$effect,$suffix) -join [char]10
