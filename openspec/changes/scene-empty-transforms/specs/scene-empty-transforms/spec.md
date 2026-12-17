## ADDED Requirements

### Requirement: Transform-only authoring

The reader SHALL accept mesh `empty` with required id, name, position and scale and optional yaw, actor and parent. All ordinary local and inherited transform checks SHALL apply.

#### Scenario: Parent without a renderer
- **WHEN** empty node 1 groups a mesh or another empty object
- **THEN** preserve it in local and world inspection without synthesizing spin, layer, tint or color and compose the world pose of descendants

#### Scenario: Invalid rendering metadata
- **WHEN** an empty node declares rgb, spin, layer, tint or meshIndex, even as null or false
- **THEN** reject the entire input

### Requirement: Geometry-only player representation

The cooker and standalone player builds SHALL exclude empty nodes from BE2, actor binding queries and material requirements after evaluating their effect on children.

#### Scenario: Mixed geometry
- **WHEN** a scene contains a transform group and primitive or GLB descendants, or a standalone empty leaf
- **THEN** emit exactly the same geometry as a manually flattened version without any empty nodes

#### Scenario: Nothing to draw
- **WHEN** all nodes are empty
- **THEN** reading MUST succeed, but cooking, building and publishing MUST report missing renderable content without replacing prior usable output
