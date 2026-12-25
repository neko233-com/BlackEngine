## 1. BVH + temporal GI

- [x] 1.1 Add `src/render/RayTracingAccel.wang` (Q16 BVH, ray-AABB slab, temporal EMA), `tests/RayTracingAccel.test.wang` 2/2 VM+native, `scripts/kiri/rt-accel-check.wang` Windows PE32+ Wine.
- [x] 1.2 Add `web/rt_accel.mjs`, `web/rt_probe.wgsl`, `web/temporal_gi.wgsl`, `web/rt_accel.test.mjs`, `web/verify-rt-gi.mjs`; wire into `web/player.mjs` + `tools/pack-web.ps1`.

## 2. Editor material viewport

- [x] 2.1 Extend `ShaderGraphPanel.wang` / `Editor.wang` with `BindTexture`, `RenderMaterialSphere`, `Save`, `Load`; `tests/EditorShaderGraph.test.wang` 2/2 VM+native, strict ownership ok.
- [x] 2.2 Extend `scripts/kiri/editor-sg-check.wang`: Windows PE32+ Wine `kiri-editor-sg-ok`.

## 3. Verification

- [x] 3.1 `node web/verify-rt-gi.mjs`: `{"ok":true,"triangles":32,"bvhNodes":11,"probes":256,"rays":16,"rawDeltas":[...,0.11133],"deltas":[...,0.00696,0.02261]}`.
- [x] 3.2 Formal `-Quality ultra` package Chrome `apple metal-3`: `state=playing, giProbes=864, giBvhNodes=11, giFrame=1, vsmResident=4, vgLive=1`, console errors `[]`.

## 4. Follow-ups

- [ ] 4.1 Hardware RT BLAS/TLAS, raygen/SBT, motion-vector/variance-guided temporal reprojection, native Metal/Vulkan/D3D12 SDK compilation and device readback.
