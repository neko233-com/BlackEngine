# Compile only the selected shader variant in the private packaging directory.
# Keep the GPU ABI and math in sync with ../android/shaders/{player,sprite}.
param([Parameter(Mandatory)][string]$Directory,[Parameter(Mandatory)][string]$Fxc,[switch]$Sprites,[switch]$Particles,[switch]$Post,[switch]$StaticTwoTextures)
$ErrorActionPreference = 'Stop'
if (!(Test-Path -LiteralPath $Fxc -PathType Leaf)) { throw 'D3D12 packaging requires Windows SDK x64 fxc.exe' }
if ($StaticTwoTextures -and ($Sprites -or $Particles -or $Post)) { throw 'StaticTwoTextures requires the plain 3D shader' }

$common = @'
// 25 x float4 (400 bytes) at b0. Round to 512 bytes for a 256-byte CBV unit.
cbuffer Player : register(b0) {
    column_major float4x4 vp;
    float4 sun;
    float4 frame;       // ambient, h/w, yaw, verified tint (-1 = embedded)
    float4 poses[17];   // [0].x camera yaw, [1..16] translation + local yaw
    float lift;
    float gameFit;
    float2 viewport;
    float indirect;
};
Texture2DArray<float4> detailMap : register(t0);
SamplerState linearRepeat : register(s0);

float3 unpackRGB(uint rgb) {
    return float3(rgb >> 16u, (rgb >> 8u) & 255u, rgb & 255u) / 255.0;
}
'@

$shader = if ($Sprites) {
    @'
struct Sprite {
    float4 rect : TEXCOORD0;   // normalized center and dimensions
    float4 style : TEXCOORD1;  // tile, RGB24, opacity, clockwise radians
};
struct SpritePixel {
    float4 position : SV_Position;
    float2 uv : TEXCOORD0;
    nointerpolation int2 origin : TEXCOORD1;
    nointerpolation float4 tint : COLOR0;
};

SpritePixel VSMain(Sprite instance, uint id : SV_VertexID) {
    static const float2 corners[6] = {
        float2(0,0), float2(1,0), float2(1,1),
        float2(0,0), float2(1,1), float2(0,1)
    };
    SpritePixel o;
    float2 corner = corners[id];
    o.uv = float2(instance.rect.z < 0.0 ? 1.0 - corner.x : corner.x, corner.y);
    float2 local = (corner - 0.5) * abs(instance.rect.zw) * viewport;
    float s, c;
    sincos(instance.style.w, s, c);
    float2 rotated = float2(c * local.x - s * local.y, s * local.x + c * local.y);
    float2 pos = instance.rect.xy + rotated / viewport;
    o.position = float4(pos * float2(2.0,-2.0) + float2(-1.0,1.0), 0.5, 1.0);
    int tile = (int)instance.style.x;
    o.origin = int2(tile & 15, tile >> 4) * 32;
    o.tint = float4(unpackRGB((uint)instance.style.y), instance.style.z);
    return o;
}

float4 PSMain(SpritePixel i) : SV_Target {
    // Point-fetch only the selected tile. Do not wrap across tile boundaries.
    // Tie-break interpolation error at exact pixel-center boundaries (1/8192 texel).
    int2 texel = i.origin + clamp((int2)floor(i.uv * 32.0 + 1.0/8192.0), int2(0,0), int2(31,31));
    return detailMap.Load(int4(texel, 0, 0)) * i.tint;
}
'@
} else {
    @'
struct MeshVertex {
    float3 position : POSITION;
    float3 normal : NORMAL;
    float albedo : COLOR0;
    float3 pivot : TEXCOORD0;
    float bindingCode : TEXCOORD1;
};
struct MeshPixel {
    float4 position : SV_Position;
    float3 color : COLOR0;
    float2 detailUV : TEXCOORD0;
    nointerpolation int detailLayer : TEXCOORD1;
};

float3 yaw(float3 v, float a) {
    float s, c;
    sincos(a, s, c);
    return float3(c * v.x + s * v.z, v.y, c * v.z - s * v.x);
}

MeshPixel VSMain(MeshVertex v) {
    MeshPixel o;
    float3 local = v.position - v.pivot;
    float3 axis = abs(v.normal);
    // Unanimated local projection; dominant-axis ties prefer X, then Y.
    o.detailUV = axis.x >= max(axis.y, axis.z) ? local.zy :
                 (axis.y >= axis.z ? local.xz : local.xy);
    int raw = (int)v.bindingCode;
    int actor = raw >> 10;
    int code = raw & 1023;
    float4 pose = actor == 0 ? float4(0,0,0,0) : poses[actor];
    int flags = code == 0 ? 0 : (code == 1 ? 7 : code - 256);
    o.detailLayer = flags >> 2;
    float angle = ((flags & 1) != 0 ? frame.z : 0.0) + pose.w;
    float3 world = yaw(local, angle) + v.pivot;
    if ((flags & 1) != 0) world.y += lift;
    world += pose.xyz;
    if (poses[0].x != 0.0) world = yaw(world, poses[0].x);
    float4 p = pose.w == 100.0 ? float4(2,2,2,1) : mul(vp, float4(world,1.0));
    p.x *= frame.y;
    if (gameFit > 0.0) p.xy *= gameFit;
    // BE2 OpenGL clip depth [-w,w] -> D3D [0,w]. Keep Y up in NDC.
    p.z = (p.z + p.w) * 0.5;
    o.position = p;
    uint rgb = (uint)(((flags & 2) != 0 && frame.w >= 0.0) ? frame.w : v.albedo);
    float diffuse = max(0.0, dot(yaw(v.normal, angle), -sun.xyz));
    o.color = unpackRGB(rgb) * saturate(frame.x + diffuse * sun.w + unpackRGB((uint)indirect) * 0.125);
    return o;
}

float4 PSMain(MeshPixel i) : SV_Target {
    float3 lit = i.color;
    uint w, h, layers;
    detailMap.GetDimensions(w, h, layers);
    if (i.detailLayer > 0 && (uint)i.detailLayer <= layers) {
        float4 texel = detailMap.SampleLevel(linearRepeat, float3(i.detailUV, i.detailLayer - 1), 0.0);
        lit *= lerp(float3(1,1,1), texel.rgb, texel.a);
    }
    return float4(lit,1.0);
}
'@
}
if ($StaticTwoTextures) {
    $common=$common.Replace('Texture2DArray<float4> detailMap : register(t0);',"Texture2D<float4> detail0 : register(t0);`nTexture2D<float4> detail1 : register(t1);")
    $old=@'
    uint w, h, layers;
    detailMap.GetDimensions(w, h, layers);
    if (i.detailLayer > 0 && (uint)i.detailLayer <= layers) {
        float4 texel = detailMap.SampleLevel(linearRepeat, float3(i.detailUV, i.detailLayer - 1), 0.0);
        lit *= lerp(float3(1,1,1), texel.rgb, texel.a);
    }
'@
    $new=@'
    if (i.detailLayer == 1 || i.detailLayer == 2) {
        float4 texel = i.detailLayer == 1 ? detail0.SampleLevel(linearRepeat, i.detailUV, 0.0) : detail1.SampleLevel(linearRepeat, i.detailUV, 0.0);
        lit *= lerp(float3(1,1,1), texel.rgb, texel.a);
    }
'@
    if (!$shader.Contains($old)) { throw 'Unexpected stock mesh shader' }
    $shader=$shader.Replace($old,$new)
}
function Compile-Stage([string]$source,[string]$stage,[string]$name) {
    $output=Join-Path $Directory "$name.cso"
    & $Fxc /nologo /WX /Ges /O3 /Qstrip_reflect /Qstrip_debug /Qstrip_priv /T "${stage}_5_0" /E ($stage.ToUpperInvariant()+'Main') /Fo $output $source
    if ($LASTEXITCODE) { throw "Failed to compile D3D12 $name shader" }
    $bytes=[IO.File]::ReadAllBytes($output)
    if ($bytes.Length -lt 32 -or [Text.Encoding]::ASCII.GetString($bytes,0,4) -cne 'DXBC' -or
        [BitConverter]::ToUInt32($bytes,24) -ne $bytes.Length) { throw "Invalid D3D12 $name shader container" }
}
$source=Join-Path $Directory 'player.hlsl'
Set-Content -LiteralPath $source -Value @($common,$shader) -Encoding ascii
Compile-Stage $source vs vertex
Compile-Stage $source ps pixel
if ($Post) {
    $source=Join-Path $Directory 'post.hlsl'
    Compile-Stage $source vs post-vs
    Compile-Stage $source ps post-ps
}

if ($Particles) {
    $billboard = @'
struct Particle {
    float4 center : TEXCOORD0; // projected OpenGL clip position
    float4 style : TEXCOORD1;  // clip half-size xy, RGB24, opacity
};
struct ParticlePixel {
    float4 position : SV_Position;
    float2 corner : TEXCOORD0;
    nointerpolation float4 tint : COLOR0;
};

ParticlePixel VSMain(Particle instance, uint id : SV_VertexID) {
    static const float2 corners[6] = {
        float2(-1,-1), float2(1,-1), float2(1,1),
        float2(-1,-1), float2(1,1), float2(-1,1)
    };
    ParticlePixel o;
    o.corner = corners[id];
    float4 p = instance.center;
    p.xy += o.corner * instance.style.xy;
    p.z = (p.z + p.w) * 0.5;
    o.position = p;
    o.tint = float4(unpackRGB((uint)instance.style.z), instance.style.w);
    return o;
}

float4 PSMain(ParticlePixel i) : SV_Target {
    float falloff = max(0.0, 1.0 - dot(i.corner, i.corner));
    return float4(i.tint.rgb, i.tint.a * falloff);
}
'@
    $source=Join-Path $Directory 'particle.hlsl'
    Set-Content -LiteralPath $source -Value @($common,$billboard) -Encoding ascii
    Compile-Stage $source vs particle-vs
    Compile-Stage $source ps particle-ps
}
