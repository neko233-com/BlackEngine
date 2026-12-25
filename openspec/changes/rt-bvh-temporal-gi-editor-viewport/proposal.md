## Why

The compute GI probe bake used brute-force triangle scan without temporal denoising, and the Engine Editor ShaderGraph panel lacked texture binding, a 3D material viewport and save/reload.

## What Changes

- Add `src/render/RayTracingAccel.wang` (Q16 deterministic BVH + temporal neighborhood-clamped EMA denoiser) and `tests/RayTracingAccel.test.wang`.
- Add `web/rt_accel.mjs`, `web/rt_probe.wgsl`, `web/temporal_gi.wgsl`, `web/rt_accel.test.mjs`, `web/verify-rt-gi.mjs`, and wire BVH RT GI + temporal denoising into `web/player.mjs` and `tools/pack-web.ps1`.
- Extend `src/editor/ShaderGraphPanel.wang` and `src/editor/Editor.wang` with `BindTexture`, `RenderMaterialSphere` (UV sphere shaded by bound texture + CPU graph preview), `Save` and `Load`; extend `tests/EditorShaderGraph.test.wang` and `scripts/kiri/editor-sg-check.wang`.

## Capabilities

### New Capabilities

- `rt-bvh-temporal-gi-editor-viewport` defines BVH-accelerated GI with temporal denoising and Editor material viewport/save-reload.

## Impact

WebGPU high/ultra tiers now use BVH + temporal denoising; native SDK compilation of hardware RT BLAS/TLAS still requires DXC/Vulkan SDK/Xcode `metal` and real devices.
