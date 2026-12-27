#requires -Version 7.7
$ErrorActionPreference = 'Stop'
$metal = & "$PSScriptRoot/../windows/post-shader.ps1" -Backend metal-dynamic
$binding = 'constant int* values [[buffer(0)]]) {'
$apply = 'return applyVolume(scene, values, int2(pos.xy), int2(scene.get_width(), scene.get_height()));'
if (!$metal.Contains($binding) -or !$metal.Contains($apply)) { throw 'Invalid dynamic Metal post template' }
$metal.Replace($binding,'constant int* values [[buffer(0)]], constant float4 &fade [[buffer(1)]]) {').Replace(
    $apply,'const float4 graded = applyVolume(scene, values, int2(pos.xy), int2(scene.get_width(), scene.get_height())); return mix(graded, float4(fade.xyz, graded.a), fade.w);')
