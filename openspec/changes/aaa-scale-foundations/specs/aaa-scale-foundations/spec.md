## ADDED Requirements

### Requirement: ShaderGraph accepts large graphs and 16-bit node ids

The optional ShaderGraph compiler SHALL accept 2..4096 nodes, unique node ids and references in 1..65535, a graph file up to 4 MiB and up to 524288 JSON tokens, while rejecting anything above those bounds.

#### Scenario: A 301-node chain with high ids

- **WHEN** a graph contains a 301-node dependency chain and another valid graph uses node id 65535
- **THEN** both compile, the chain emits nodes up to `n300`, id 65535 can be edited transactionally, and a 4097-node graph or id 65536 is rejected

### Requirement: VirtualGeometry supports large triangle sets without full-table cluster scans

The optional VirtualGeometry module SHALL accept at most 16777216 triangles, derive at most 1048576 clusters and support leaf group sizes 1..1024, while keeping strict ownership and using id/child maps for selection and rendering.

#### Scenario: More than 4096 triangles

- **WHEN** 4097 triangles are registered and `BuildHierarchy` is called with group size 64 or 1024
- **THEN** construction succeeds with the expected bounded cluster count, one root covering 4097 triangles, and selection includes only reachable children

#### Scenario: Invalid size or capacity

- **WHEN** group size exceeds 1024, leaf error is out of range, or the derived cluster count exceeds 1048576
- **THEN** construction returns an error without adding clusters

### Requirement: Capacity audit distinguishes protocol limits from content limits

The project SHALL document which 65535/65536 limits are fixed wire or representation semantics and which content limits block AAA-scale scenes.

#### Scenario: Planning a capacity increase

- **WHEN** a team proposes raising a limit
- **THEN** the audit identifies whether it is a protocol limit, a raised authoring limit or a remaining blocker such as BE2 scenes, GPU cluster shading, streaming, occlusion or GPU GI/ray tracing
