## Why

VirtualGeometry had hierarchy selection and a WGSL cull core, but no page container, no host IO boundary, no bounded residency plan and no occlusion path. Large projects need explicit streaming and conservative occlusion semantics before renderer integration.

## What Changes

- Add `src/graphics/VirtualGeometryStream.wang`: deterministic cluster pages, a little-endian binary page container, a `PageSource` IO interface and a transactional `Streamer` with byte/count budgets and eviction.
- Add `VgOcclusion`, `OcclusionNew/Clear/Set/Fill` and `SelectOccluded` to `src/graphics/VirtualGeometry.wang` for conservative CPU depth-buffer occlusion.
- Verify both cores in VM and native, strict ownership, and update the scale audit and parity notes.

## Capabilities

### New Capabilities

- `virtual-geometry-stream-occlusion` defines page encoding, bounded streaming steps and conservative CPU cluster occlusion.

## Impact

Only optional VirtualGeometry modules/tests/docs change. File IO remains behind a host `PageSource`; no async filesystem scheduler, GPU HZB, engine renderer integration or indirect draw is added.
