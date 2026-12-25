## ADDED Requirements

### Requirement: Build a deterministic cluster hierarchy

The module SHALL derive one bounded cluster tree from the registered triangle list without changing existing public signatures.

#### Scenario: Ten triangles grouped by four

- **WHEN** ten triangles are registered and `BuildHierarchy(mesh, 4, 100)` succeeds
- **THEN** three leaves cover 4, 4 and 2 triangles, two parents merge them into one root, and the root reports all ten triangles with the union bounds

#### Scenario: Error thresholds select levels

- **WHEN** the hierarchy is selected with limits 0, 65636 and 131172
- **THEN** the selected clusters are the three leaves, the middle parent plus the last leaf, and the single root respectively, each covering ten triangles

### Requirement: Reject invalid construction atomically

Construction SHALL validate its inputs before adding clusters.

#### Scenario: Invalid budget or existing clusters

- **WHEN** the mesh already has clusters, the group size is outside 1..1024, the leaf error is out of range, the mesh is empty, it has more than 16777216 triangles or it derives more than 1048576 clusters
- **THEN** construction returns an error and leaves the cluster list unchanged
