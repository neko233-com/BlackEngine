## 1. Signed quality channel

- [x] 1.1 Add BPQ1 header emit/validation to `tools/publish-bundle.ps1` and `tools/test-live-quality-channel.ps1`.
- [x] 1.2 Add BPQ1 parsing to `web/bundle.mjs`, forwarding to `web/updates.mjs` and live scale/diagnostics application in `web/player.mjs`.

## 2. Mask feedback and live clusters

- [x] 2.1 Add `CullShaderWithMask()` in `src/graphics/VirtualGeometryGpu.wang`, generate `web/virtual-geometry-cull-mask.wgsl`, add `attachMask`/`rebindMask` and stable `maskBuffer` across resizes.
- [x] 2.2 Add `web/live_clusters.mjs` + `web/live_clusters.test.mjs`; wire live clusters and real VP camera into `web/player.mjs` and `tools/pack-web.ps1`.

## 3. Verification

- [x] 3.1 `tools/test-live-quality-channel.ps1`: `{"ok":true,"format":"BPQ1","tier":2,"overrides":"gi_probes=128,render_scale_percent=80","signature":"ok","web":"ok"}`.
- [x] 3.2 `tests/VirtualGeometryGpu.test.wang` 3/3 VM+native; `node --test web/live_clusters.test.mjs` 2/2; `web/catalog.test.mjs` + `web/bundle.test.mjs` 7/7.
- [x] 3.3 Formal `pack-web.ps1 -BaseScene ... -Quality ultra` Chrome `apple metal-3`: `state=playing, vgLive=1, vgLevels=3, vgClusters=17, vgVisible=17, vgTriangles=96, vgMaskFeedback=1, visibilityBuffer=1, giProbes=864, vsmResident=4`, no console errors.

## 4. Follow-ups

- [ ] 4.1 Temporal GI denoising, hardware RT BLAS/TLAS, native Metal/Vulkan/D3D12 compute GI and visibility-buffer paths.
- [ ] 4.2 Interactive ShaderGraph GUI node editor and real-time GPU preview window.
