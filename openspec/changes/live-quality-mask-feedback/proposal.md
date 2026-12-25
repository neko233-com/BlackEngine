## Why

Signed live quality updates and GPU visibility-mask feedback are needed for production scalability: quality must be adjustable without changing gameplay state, and cluster culling must consume actual screen occupancy while supporting arbitrary-depth live scenes.

## What Changes

- Add signed BE4 `BPQ1` live quality override channel in `tools/publish-bundle.ps1`, `web/bundle.mjs`, `web/updates.mjs`, `web/player.mjs`, with bounded integer overrides and `tools/test-live-quality-channel.ps1`.
- Add `CullShaderWithMask()` in `src/graphics/VirtualGeometryGpu.wang` and generated `web/virtual-geometry-cull-mask.wgsl`; `VisibilityBuffer` keeps a stable 8x8 tile occupancy buffer fed back into cull via `VirtualGeometryPipeline.attachMask/rebindMask`.
- Add `web/live_clusters.mjs` building multi-level arbitrary-depth cluster hierarchies from decoded BE2/BEM3 VBO plus real camera recovery from the scene VP matrix; wire into `web/player.mjs` for high/ultra tiers and rebuild on live scene updates.

## Capabilities

### New Capabilities

- `live-quality-mask-feedback` defines signed BPQ1 quality overrides, tile-mask-feedback cluster culling, and live-scene cluster hierarchies.

## Impact

BPK1/2/3/4 catalogs remain compatible. Hardware RT pipelines and native Metal/Vulkan/D3D12 paths remain follow-ups.
