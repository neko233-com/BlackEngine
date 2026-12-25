## 1. Streaming pages

- [x] 1.1 Add `VirtualGeometryStream.wang` with `Pages`, `EncodePage`, `DecodePage`, `PageSource` and transactional `Streamer`.
- [x] 1.2 Verify round trip, bad magic/version/truncation, eviction, reuse, skipped loads, budget limits and rejected-step rollback in `tests/VirtualGeometryStream.test.wang`: 5/5 VM and 5/5 native, strict ownership 0 violations.
- [x] 1.3 Add `FileSource` for `<root>/page-<id>.vgp` with stat guard, symlink/size rejection and missing-file rollback; async `loadPagesAsync` and fetch loader covered by `node --test web/virtual_geometry.test.mjs` 5/5.

## 2. CPU occlusion

- [x] 2.1 Add `VgOcclusion`, `OcclusionNew/Clear/Set/Fill` and `SelectOccluded` to `VirtualGeometry.wang`.
- [x] 2.2 Verify full coverage, uncovered, partial coverage, invalid buffers and empty cells in `tests/VirtualGeometry.test.wang`: 7/7 VM and 7/7 native, strict ownership 0 violations (4 modules, 87 functions, 8 structs).

## 3. Evidence and limits

- [x] 3.1 Update `docs/virtual-geometry.md`, `docs/scale-limits.md`, `docs/unity-parity.md` and OpenSpec tasks; verification host is macOS Apple M4, Linux intentionally ignored, Windows not available in this environment.
- [ ] 3.2 Add asynchronous file/network page IO, decompression and renderer upload; wire `Streamer` and occlusion into engine GPU cluster pipeline with HZB/indirect draw.
