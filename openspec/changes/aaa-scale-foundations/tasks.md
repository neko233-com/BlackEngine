## 1. Limits and data structures

- [x] 1.1 Raise ShaderGraph to 4096 nodes, node ids/references 1..65535, 4 MiB JSON and 524288 tokens; raise CLI input to 4 MiB.
- [x] 1.2 Raise VirtualGeometry to 16777216 triangles, 1048576 clusters and group size 1..1024; add `VgMesh.index` and `children` maps and use them in selection and rendering.
- [x] 1.3 Write `docs/scale-limits.md` separating fixed protocol limits from content capacity and listing remaining AAA blockers. Verification scope is Windows/macOS; Linux is ignored.

## 2. Verification

- [x] 2.1 ShaderGraph: `tests/ShaderGraph.test.wang` 6/6 VM and 6/6 native; `tools/test-shader-graph.ps1` returns `{"ok":true,"interpreter":6,"native":6,"modules":3,"wgslBytes":1292}`. Covers 301-node chain, id 65535, id 65535 edit, id 65536 rejection and 4097-node rejection.
- [x] 2.2 VirtualGeometry: `wang check src/graphics/VirtualGeometry.wang --ownership` passes (4 modules, 77 functions, 7 structs, ownership ok); `tests/VirtualGeometry.test.wang` 6/6 VM and 6/6 native, including 4097 triangles, group size 1024 and 4096 boundary.
- [x] 2.3 macOS Apple M4 is the only host run for this increment. Windows is not verified in this environment; Linux is out of scope per current project direction.
- [x] 2.4 Add the standalone WGSL cluster cull compute core `VirtualGeometryGpu.CullShader()` with buffer contract tests and real WebGPU dispatch evidence: 4 clusters (visible, lateral, behind, over error limit) returned `count=1 id0=1` on Chrome hardware WebGPU `apple metal-3`. Engine renderer/indirect draw wiring is not included.
- [x] 2.5 Add `VirtualGeometryStream.wang`: binary `VGSP` page round trip, `PageSource` IO boundary and transactional budgeted `Streamer`; `tests/VirtualGeometryStream.test.wang` 5/5 VM and 5/5 native (including file-backed `FileSource` and missing-file rollback), strict ownership 0 violations.
- [x] 2.6 Add `VgOcclusion` and `SelectOccluded`: conservative CPU occlusion buffer; `tests/VirtualGeometry.test.wang` 7/7 VM and 7/7 native, strict ownership 0 violations (4 modules, 87 functions, 8 structs).
- [x] 2.7 Wire WebGPU compute→indirect draw in `web/virtual_geometry.mjs`, opt-in `web/player.mjs` overlay, CPU reference parity and hardware smoke page; evidence in `openspec/changes/virtual-geometry-webgpu-pipeline/tasks.md`.

## 3. Remaining AAA blockers

- [ ] 3.1 Replace the BE2 65536-triangle scene cap with a 32-bit-index or chunked scene format across import, bake, players, workers and tests.
- [ ] 3.2 Wire the WGSL cluster cull core into the engine renderer with indirect draw/visibility buffer, then add streaming page IO and occlusion culling.
- [ ] 3.3 Add GPU GI / ray-tracing paths on supported Windows/macOS backends; keep CPU probe GI limits explicit until then.
