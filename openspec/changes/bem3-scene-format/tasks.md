## 1. Format and tooling

- [x] 1.1 Add `src/tools/ConvertBem3.wang` and `cook-scene.ps1 -Bem3`; validate 1..1048576 triangles, 1..65536 chunk size, 128 MiB cap.
- [x] 1.2 Add BEM3 decoding to `web/geometry.mjs`, raise `sceneLimit`, and accept BEM3 in `web/player.mjs`, `web/verify-player.mjs` and `pack-web.ps1 -BaseScene`.

## 2. Verification

- [x] 2.1 `node --test web/bem3.test.mjs`: 3/3 pass (chunk roundtrip, malformed header/chunk/length/NaN rejection, 65537-triangle decode).
- [x] 2.2 `node --test web/behavior.test.mjs web/layers.test.mjs`: 11/11 pass, BE2 unchanged.
- [x] 2.3 `cook-scene.ps1 -Bem3` on `assets/behavior.scene.json`: 32 triangles, BEM3 bytes 4732 vs BE2 4704; decoded uniforms/vertices/behavior equal byte-for-byte; behavior rows 3.
- [x] 2.4 Staged full WebGPU Player with BEM3 `base.bemesh` (244 B) plus baked VGSP/VGG1 cluster assets: `verify-player.mjs` passes; Chrome `apple metal-3` state `playing`, `vgClusters=3`, `vgTriangles=10`, 12 compute + 12 indirect `[0,3]`, no console events.

## 3. Follow-ups

- [ ] 3.1 Add BEM3 support to native Windows/macOS/iOS/Android players and signed hot-update streams.
- [ ] 3.2 Stream BEM3 chunks directly to GPU buffers instead of decoding into one VBO; add chunk-level CRC/layout hash.
