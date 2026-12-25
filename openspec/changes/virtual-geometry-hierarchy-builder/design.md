## Decisions

`BuildHierarchy` consumes the flat triangle list already appended by `TriAdd`. Consecutive triangles are grouped into leaves of at most `group_size` (1..1024). Each leaf stores its triangle range and exact Q16 bounds. Each higher level pairs adjacent nodes, unions bounds, sums triangle counts and raises the error by 65536 (one world unit) above the larger child. An odd trailing node is promoted unchanged until it is paired at a later level, so there is always exactly one root and no duplicate triangle count.

The builder rejects a non-empty cluster list, invalid group size, negative or oversized leaf error, empty/malformed triangle storage, more than 16777216 triangles or more than 1048576 derived clusters before mutating the mesh. `VgMesh.index` and `children` maps are filled during construction so selection and rendering do not scan every cluster. Existing `ClusterAdd`, `TriAdd` and `CameraSetFrustum` signatures stay unchanged; their bodies delegate to methods on `VgMesh` and `VgCamera`, which satisfies the single-owner checker without changing callers.

## Risks / Trade-offs

Grouping is by triangle order, not spatial locality, so clusters may have loose bounds. Error is a deterministic level counter rather than a measured geometric deviation. A selected parent reports the sum of child triangles; rendering still uses the existing cluster-origin preview path, not a real index buffer or GPU cluster shader.
