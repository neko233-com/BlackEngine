## 1. Builder and ownership

- [x] 1.1 Add `BuildHierarchy(mesh, group_size, leaf_error)` with bounded validation, leaf grouping, adjacent pairing, union bounds, triangle sums and per-level Q16 error. Scale limits are 16777216 triangles, 1048576 clusters and group size 1..1024; `VgMesh` keeps `index` and `children` maps for non-quadratic selection and rendering.
- [x] 1.2 Move mutation behind `VgMesh` and `VgCamera` methods while keeping `ClusterAdd`, `TriAdd`, `CameraSetFrustum` and `BuildHierarchy` signatures unchanged; strict ownership now reports 0 violations.

## 2. Verification

- [x] 2.1 `wang check src/graphics/VirtualGeometry.wang --ownership` passes (4 modules, 77 functions, 7 structs, ownership ok).
- [x] 2.2 `tests/VirtualGeometry.test.wang` passes 6/6 in VM and 6/6 native on macOS Apple M4 (2026-12-25), covering the new grouping/error/bounds tests, 4097-triangle and group_size=1024 cases, single-leaf and rejection cases, and all four prior selection tests.
- [x] 2.3 Update `docs/virtual-geometry.md` and the Unity parity table with the builder and remaining GPU/streaming boundaries.
- [x] 2.4 Add `src/graphics/VirtualGeometryGpu.wang` WGSL compute cluster cull core and `tests/VirtualGeometryGpu.test.wang` (2/2 VM+native, ownership ok). Real Chrome hardware WebGPU dispatch on 2026-12-25 returned `count=1 id0=1` for four test clusters. Renderer wiring, indirect draw, streaming IO and occlusion remain open.

## 3. Follow-ups

- [ ] 3.1 Replace triangle-order grouping with spatially coherent clustering and measured geometric error.
- [ ] 3.2 Wire selected clusters into real index buffers, GPU cluster shaders, streaming IO and occlusion culling.
