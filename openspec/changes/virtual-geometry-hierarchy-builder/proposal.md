## Why

The optional VirtualGeometry module can select a hand-authored cluster hierarchy, but real meshes need a deterministic way to produce that hierarchy from their triangle list. The current mutating helpers also fail the strict ownership check.

## What Changes

- Add `BuildHierarchy(mesh, group_size, leaf_error)` to group consecutive triangles into leaf clusters and pair adjacent nodes into a single root.
- Keep the existing public function signatures while moving mutation into `VgMesh` and `VgCamera` methods so strict ownership passes.
- Cover grouping, error thresholds, bounds, rejection paths and VM/native parity.

## Capabilities

### New Capabilities

- `virtual-geometry-hierarchy-builder` defines deterministic cluster construction from registered triangles.

## Impact

Only the optional `src/graphics/VirtualGeometry.wang` module and its tests/docs change. This remains a CPU Q16 LOD selector; it does not add GPU cluster shaders, streaming IO or occlusion culling.
