# Shared desktop/mobile LDR grading math.
param([Collections.IDictionary]$Volume,
      [Parameter(Mandatory)][ValidateSet('wgl','d3d12','d3d12-dynamic','vulkan','effect','metal-dynamic','vulkan-dynamic')][string]$Backend)
$ErrorActionPreference='Stop'
$fields='brightness','contrast','saturation','vignette_strength','vignette_radius','bloom_threshold','bloom_strength','tonemap'
$math=@'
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
if ($Backend -eq 'metal-dynamic') {
    $defines=for($index=0;$index -lt $fields.Count;++$index){
        '#define POST_'+$fields[$index].ToUpperInvariant()+' (values['+$index+'])'
    }
    $body=$math.Replace('float4 applyVolume(int2', 'float4 applyVolume(SceneTexture sourceColor, constant int* values, int2')
    $body=[regex]::Replace($body,'(?m)^#if ([^\r\n]+)','if ($1) {')
    $body=[regex]::Replace($body,'(?m)^#endif\r?$','}')
    $effect=(@('#define readColor(pixel) sourceColor.read(uint2(pixel))')+$defines+$body -join [char]10)
    return @'
#include <metal_stdlib>
using namespace metal;
using SceneTexture = texture2d<float, access::read>;
vertex float4 postVertex(uint id [[vertex_id]]) {
    return float4(id == 1u ? 3.0f : -1.0f, id == 2u ? 3.0f : -1.0f, 0.0f, 1.0f);
}
'@+[char]10+$effect+[char]10+@'
fragment float4 postFragment(float4 pos [[position]], SceneTexture scene [[texture(0)]],
                             constant int* values [[buffer(0)]]) {
    return applyVolume(scene, values, int2(pos.xy), int2(scene.get_width(), scene.get_height()));
}
'@
}
if ($Backend -eq 'd3d12-dynamic') {
    if (!$Volume -or !$Volume.Contains('enabled')) { throw 'Dynamic D3D12 post requires a validated baseline volume' }
    $members='gradeA.x','gradeA.y','gradeA.z','gradeA.w','gradeB.x','gradeB.y','gradeB.z','gradeB.w'
    $defines=for($i=0;$i -lt $fields.Count;$i++) {
        $key=$fields[$i]
        if (!$Volume.Contains($key)) { throw "Missing D3D12 baseline post property $key" }
        $base=([int]$Volume[$key]).ToString([Globalization.CultureInfo]::InvariantCulture)
        '#define POST_'+$key.ToUpperInvariant()+' (presentationState.x!=0 ? '+$members[$i]+' : '+$base+')'
    }
    $enabled=if ($Volume.enabled) { 'true' } else { 'false' }
    $body=[regex]::Replace($math.Replace('#if POST_TONEMAP','#if POST_TONEMAP != 0'),'(?m)^#if ([^\r\n]+)','if ($1) {')
    $body=[regex]::Replace($body,'(?m)^#endif\r?$','}')
    $prefix=@'
Texture2D<float4> sourceColor : register(t0);
Texture2D<float> captionCoverage : register(t1);
// The normal scene occupies c0..c24 in the same per-slot upload allocation.
cbuffer Presentation : register(b0) {
    int4 gradeA : packoffset(c25); // brightness, contrast, saturation, vignette strength
    int4 gradeB : packoffset(c26); // vignette radius, bloom threshold and strength, tonemap
    int4 presentationState : packoffset(c27); // cohort active, grade enabled, fade RGB24, opacity Q8
    int4 captionBounds : packoffset(c28); // left, top, width, height; zero height means absent
};
float4 readColor(int2 p) { return sourceColor.Load(int3(p,0)); }
float4 VSMain(uint id : SV_VertexID) : SV_Position {
    return float4(id==1 ? 3.0 : -1.0, id==2 ? 3.0 : -1.0, 0.0, 1.0);
}
'@
    $suffix=@'
float4 PSMain(float4 pos : SV_Position) : SV_Target {
    uint width,height;
    sourceColor.GetDimensions(width,height);
    int2 p=int2(pos.xy);
    bool gradeEnabled=presentationState.x!=0 ? presentationState.y!=0 : BASELINE_ENABLED;
    float4 result=gradeEnabled ? applyVolume(p,int2(width,height)) : readColor(p);
    int rgb=presentationState.z;
    float3 fade=float3((rgb>>16)&255,(rgb>>8)&255,rgb&255)/255.0;
    result.rgb=lerp(result.rgb,fade,float(presentationState.w)/256.0);
    int2 captionPixel=p-captionBounds.xy;
    if (all(captionPixel>=0) && all(captionPixel<captionBounds.zw)) {
        float coverage=captionCoverage.Load(int3(captionPixel,0));
        result.rgb=lerp(result.rgb*0.34,1.0,coverage);
    }
    return result;
}
'@
    return (@($prefix)+$defines+$body+$suffix.Replace('BASELINE_ENABLED',$enabled) -join [char]10)
}
if ($Backend -ne 'vulkan-dynamic') {
    if (!$Volume) { throw "The $Backend post shader requires a validated volume" }
    $defines=foreach ($key in $fields) {
        '#define POST_'+$key.ToUpperInvariant()+' ('+([int]$Volume[$key]).ToString([Globalization.CultureInfo]::InvariantCulture)+')'
    }
    $effect=($defines -join [char]10)+[char]10+$math
}
if ($Backend -eq 'effect') { return $effect }
if ($Backend -in 'vulkan','vulkan-dynamic') {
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
    if ($Backend -eq 'vulkan-dynamic') {
        $uniform='layout(push_constant, std430) uniform PostParameters { int values[11]; } post;'
        $defines=for($index=0;$index -lt $fields.Count;++$index){
            '#define POST_'+$fields[$index].ToUpperInvariant()+' (post.values['+$index+'])'
        }
        $body=[regex]::Replace($math.Replace('#if POST_TONEMAP','#if POST_TONEMAP != 0'),'(?m)^#if ([^\r\n]+)','if ($1) {')
        $body=[regex]::Replace($body,'(?m)^#endif\r?$','}')
        $effect=(@($uniform)+$defines+$body -join [char]10)
        $suffix=@'
void main() {
    ivec2 pixel=ivec2(gl_FragCoord.xy);
    resultColor=post.values[8]!=0 ? applyVolume(pixel,textureSize(sourceColor,0)) : readColor(pixel);
    int rgb=post.values[9];
    vec3 fade=vec3((rgb>>16)&255,(rgb>>8)&255,rgb&255)/255.0;
    resultColor.rgb=mix(resultColor.rgb,fade,float(post.values[10])/256.0);
}
'@
    }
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
