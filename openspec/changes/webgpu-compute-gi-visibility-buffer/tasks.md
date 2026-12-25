## 1. Compute GI

- [x] 1.1 Add `web/lumen_gi.wgsl`, `web/lumen_gi.mjs`, `web/lumen_gi.test.mjs`, `web/verify-lumen-gi.mjs`.
- [x] 1.2 Wire probe bake and fragment sampling into `web/player.mjs` + `web/player_vsm.wgsl` for high/ultra.

## 2. Visibility buffer

- [x] 2.1 Publish `firstInstance = slot` in `src/graphics/VirtualGeometryGpu.wang`, regenerate `web/virtual-geometry.wgsl`, add `encodeCull`.
- [x] 2.2 Add `web/visibility_buffer.wgsl`, `web/visibility_buffer.mjs`, `web/verify-visibility-buffer.mjs`; wire into `web/player.mjs` and `tools/pack-web.ps1`.

## 3. Verification

- [x] 3.1 `node web/verify-lumen-gi.mjs`: `{"ok":true,"adapter":"apple metal-3","probes":256,"triangles":32,"rays":16,"nonZero":256,"min":0.367,"max":0.765}`.
- [x] 3.2 `node web/verify-visibility-buffer.mjs`: `{"ok":true,"clusters":3,"triangles":10,"tiles":336,"occupiedTiles":13,"nonBackgroundPixels":189}`.
- [x] 3.3 Formal `pack-web.ps1 -BaseScene ... -Quality ultra -VirtualGeometry ...`: `state=playing, visibilityBuffer=1, vgVisible=3, giProbes=864, vsmResident=4`, console errors `[]`, visible composite frame.

## 4. Follow-ups

- [ ] 4.1 Feed tile visibility mask back into cull skip decisions; add arbitrary-depth live-scene cluster hierarchies and temporal GI denoising.
- [ ] 4.2 Implement native Metal/Vulkan/D3D12 compute GI and visibility-buffer paths and hardware RT pipelines.
