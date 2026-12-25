## Why

The first ShaderGraph and VirtualGeometry increments had authoring caps suited to tests, not large projects: 64 nodes, 255 node ids, 4096 triangles and a 1..64 leaf group. Teams also need a clear separation between fixed wire-format limits such as ports/RGB24/Q16 and content-capacity limits.

## What Changes

- Raise ShaderGraph authoring limits to 4096 nodes, node ids/references 1..65535, 4 MiB JSON and 524288 tokens.
- Raise VirtualGeometry to 16777216 triangles, 1048576 clusters and `group_size` 1..1024, and keep `index`/`children` maps so selection and rendering do not scan every cluster.
- Add a scale-limit audit that lists remaining AAA blockers: BE2 65536-triangle scenes, GPU cluster shader, streaming IO, occlusion culling, GPU GI/ray tracing and CPU GI budgets.

## Capabilities

### New Capabilities

- `aaa-scale-foundations` defines the raised authoring limits, their bounded failure behavior and the distinction between protocol limits and content capacity.

## Impact

Only the optional ShaderGraph package, VirtualGeometry module, their tests and documentation change. Existing public signatures stay compatible. This does not make the engine AAA-ready and does not implement GPU cluster shading, streaming, occlusion, ray tracing or a 32-bit scene format.
