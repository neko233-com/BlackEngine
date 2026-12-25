## 1. WebGPU pipeline

- [x] 1.1 Extend `VirtualGeometryGpu.CullShader` with binding 4 `DrawIndirect` output; update contract tests and regenerate `web/virtual-geometry.wgsl` via `src/tools/VirtualGeometryShader.wang`.
- [x] 1.2 Add `web/virtual_geometry.mjs` with compute pipeline, render pipeline, indexed indirect draw, readback, CPU reference `cullReference`, packing and async page loading.
- [x] 1.3 Add opt-in `data-virtual-geometry` overlay in `web/player.mjs`; no asset load or pass when absent.

## 2. Acceptance evidence

- [x] 2.1 `node --test web/virtual_geometry.test.mjs`: 8/8 pass (CPU reference, packing, page header, async loader concurrency/dedup/errors, fetch loader HTTP errors, baked page/manifest/loadBakedClusters/frameCamera).
- [x] 2.2 `web/virtual-geometry-smoke.html` on macOS Apple M4 Chrome hardware WebGPU (`apple metal-3`, fallback false): `ok=true`, `reference=[1]`, `count=1`, `ids=[1]`, draw `{indexCount:6, instanceCount:1, firstIndex:0, baseVertex:0, firstInstance:0}`, `nonBlack=504`, red `[242,51,51,255]`, centre/right black, errors `[]`.
- [x] 2.3 `tests/VirtualGeometryGpu.test.wang`: 2/2 VM + 2/2 native; `tests/VirtualGeometryStream.test.wang`: 5/5 VM + 5/5 native (adds file-backed `FileSource` and missing-file rollback); strict ownership 0 violations.
- [x] 2.4 `docs/virtual-geometry.md`, `docs/scale-limits.md` and `docs/unity-parity.md` updated; Linux ignored, Windows not run in this environment.

- [x] 2.6 Add `VirtualGeometryBake.wang` + `src/tools/VirtualGeometryBake.wang` (OBJ -> `blackengine.vg/1` manifest + VGSP pages); `tests/VirtualGeometryBake.test.wang` 2/2 VM+native; sample 10-triangle OBJ bakes 5 clusters / 3 pages / 1928 bytes.
- [x] 2.7 Full WebGPU Player runtime staged package (`build/vg-player`) loads baked manifest/pages/geometry asynchronously: `web/verify-player.mjs` prints `Virtual geometry OK: clusters=5 pages=3 bytes=1928 triangles=10 vertices=30`; Chrome macOS M4 reads `state=playing`, `vgClusters=3`, `vgPages=3`, `vgTriangles=10`, `quality=high`, one compute dispatch and one `drawIndexedIndirect [0,3]` per frame, no console events; screenshot shows baked triangles over the base scene.
- [x] 2.8 Add VGG1 geometry sidecar (`virtual-geometry.bin`) and baked WebGPU render pipeline: `decodeGeometry`, leaf-only cluster draw ranges (`triStart*3/triCount*3`), vertex/index buffers, camera uniform/viewProj, actual `drawIndexedIndirect` triangles. Node tests 8/8 and a 128x128 offscreen baked smoke read back 264 non-black pixels with count=3 ids=[1,2,3]. `pack-web.ps1 -VirtualGeometry` was updated but is blocked by the retired `Assert-BeEmbedHostRequired "Web"` gate (Wang C++ emitter removed), so the staged runtime is used for verification.

## 3. Remaining production work

- [ ] 3.1 Replace the staged runtime fixture with a `pack-web.ps1` generated package after the wang-embed Web host gate is restored; real baked vertex/index triangles are now rendered in the staged player (further 3D scene depth, cluster raster and visibility buffer remain open).
- [ ] 3.2 Add async filesystem/network page IO, decompression, GPU upload of streamed pages and eviction feedback into the WebGPU pipeline.
- [ ] 3.3 Add Windows hardware acceptance and native Metal/Vulkan/D3D12 backends for the same compute/indirect path.
