## Why

The WGSL cluster cull core proved compute dispatch, but the engine still lacked compute-to-indirect-draw wiring, a real WebGPU render module in the player, a file-backed page source and async page-loading verification.

## What Changes

- Extend `VirtualGeometryGpu.CullShader` with binding 4 `array<DrawIndirect>`; each visible cluster writes a compact 20-byte `DrawIndirect` record with `instanceCount=1` and `firstInstance=0`.
- Add `web/virtual_geometry.mjs`: WebGPU compute cull + `drawIndexedIndirect` pipeline, CPU reference cull, packing helpers, async page loading and page-header validation.
- Wire an opt-in overlay into `web/player.mjs` (`data-virtual-geometry`) using `virtual-geometry.wgsl` and `virtual-geometry.json`.
- Add `FileSource` to `VirtualGeometryStream.wang` and verify file-backed page reads plus missing-file rollback.
- Add `web/virtual-geometry-smoke.html` for real hardware GPU acceptance and record macOS M4 output.

## Capabilities

### New Capabilities

- `virtual-geometry-webgpu-pipeline` defines compute-to-indirect-draw wiring, reference parity, opt-in player overlay, file-backed page IO and async page loading.

## Impact

This completes the macOS-verified WebGPU host path for VirtualGeometry clusters and file-backed streaming reads. Windows playback, real asset baking, async filesystem/network IO, GPU HZB and engine-native Metal/Vulkan/D3D12 backends remain separate work.
