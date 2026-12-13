#include <metal_stdlib>
using namespace metal;

vertex float4 postVertex(uint id [[vertex_id]]) {
    return float4(id == 1u ? 3.0f : -1.0f, id == 2u ? 3.0f : -1.0f, 0.0f, 1.0f);
}

using SceneTexture = texture2d<float, access::read>;
#define readColor(pixel) sourceColor.read(uint2(pixel))
// POST_EFFECT
#undef readColor

fragment float4 postFragment(float4 pos [[position]], SceneTexture scene [[texture(0)]]) {
    return applyVolume(scene, int2(pos.xy), int2(scene.get_width(), scene.get_height()));
}
