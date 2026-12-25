## Why

Production WebGPU rendering needs compute ray-traced/Lumen-class diffuse GI, cluster raster through a visibility buffer, and tile visibility masks wired into the formal player package.

## What Changes

- Add `web/lumen_gi.wgsl` and `web/lumen_gi.mjs`: deterministic Fibonacci-ray Moeller-Trumbore probe bake against baked scene triangles, GPU-resident radiance probes sampled by `web/player_vsm.wgsl`.
- Add `web/visibility_buffer.wgsl` and `web/visibility_buffer.mjs`: `drawIndexedIndirect` cluster raster to `r32uint` + `depth32float`, 8x8 tile visibility mask compute, deferred resolve shading with background discard.
- Extend `src/graphics/VirtualGeometryGpu.wang` cull shader `firstInstance = slot` so indirect draws carry cluster ids; regenerate `web/virtual-geometry.wgsl` and add `encodeCull` to `web/virtual_geometry.mjs`.
- Wire both passes into `web/player.mjs` for `-Quality high|ultra` and `-VirtualGeometry`; ship modules via `tools/pack-web.ps1`.
- Add `web/lumen_gi.test.mjs`, `web/verify-lumen-gi.mjs`, `web/verify-visibility-buffer.mjs`.

## Capabilities

### New Capabilities

- `webgpu-compute-gi-visibility-buffer` covers compute ray-traced GI probes and deferred visibility-buffer cluster raster with tile masks.

## Impact

Non-VSM/non-GI players are unchanged. Hardware RT pipelines, arbitrary-depth runtime cluster hierarchy from live scenes, and native Metal/Vulkan/D3D12 equivalents remain follow-ups.
