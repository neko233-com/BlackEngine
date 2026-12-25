## Decisions

ShaderGraph node ids and references use 32-bit integers in memory but are validated to 1..65535 so generated identifiers and JSON stay readable. The graph is capped at 4096 nodes and 4 MiB of JSON, with 524288 JSON tokens and 64-bit stable hashing. Topological ordering remains O(n^2) in the node count with a hard 4096 bound, which is predictable for editing and avoids an extra graph index. Editing an id above 255 is explicitly covered.

VirtualGeometry keeps its Q16 representation. `BuildHierarchy` allows up to 16777216 triangles, but the derived cluster count (`2*leaves-1`) is bounded to 1048576 so memory stays bounded; group size is 1..1024 and leaf error remains 0..1e9. `VgMesh` stores an id-to-cluster-index map and a parent-to-child-index map. `SelectHierarchyImpl` traverses children directly; `Render` resolves selected ids through the index map. The builder still groups consecutive triangles and raises error by one Q16 unit per level; spatial clustering and measured geometric error remain follow-ups.

Fixed limits such as TCP ports, RGB24, Q16 one and 16-bit input masks are retained because changing them changes wire/format semantics. The audit in `docs/scale-limits.md` records those separately from content capacity and lists BE2's 65536-triangle scene limit as the main remaining format blocker.

## Risks / Trade-offs

A 16M-triangle hierarchy is still built by a CPU Wang loop and can be slow at the top of the range; this change removes the low cap and quadratic lookup, not CPU build-time cost. The graph compiler still emits fragment-only `vec4` shaders. Protocol limits smaller than 65535 must not be raised just for appearance; the audit requires a format version change when capacity truly needs it.
