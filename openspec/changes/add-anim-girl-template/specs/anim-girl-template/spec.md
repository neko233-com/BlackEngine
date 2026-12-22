## ADDED Requirements

### Requirement: Dense FBX ingestion
The default binary FBX reader SHALL handle dense model hierarchies within explicit byte, object and aggregate decode budgets. Static geometry consumers SHALL be able to skip animation, pose, deformation and morph data.

#### Scenario: Many small arrays
- **WHEN** a valid document contains 196609 nodes and 65537 small arrays within the aggregate budget
- **THEN** the ordinary reader returns the document without a character-specific API

#### Scenario: Geometry projection
- **WHEN** the local model is imported through both full and mesh-only paths
- **THEN** material slots, control points, positions, normals and UVs of every emitted triangle match

#### Scenario: Explicit array boundary
- **WHEN** two bounded inputs contain 1048576 and 1048577 single-byte arrays respectively
- **THEN** the first succeeds and the second returns the array count diagnostic and no nodes

#### Scenario: Invalid ranges
- **WHEN** a skipped object's declared range escapes its parent
- **THEN** the reader fails without publishing a partial tree

### Requirement: Local character scene
The template SHALL load the supplied character from a selected local folder, render its textured geometry and expose camera, lighting, cloth and post controls.

#### Scenario: Local validation
- **WHEN** the supplied model and referenced maps are available
- **THEN** a native run draws the character and captures nonblack full HD proof frames

#### Scenario: Missing data
- **WHEN** a required model or texture is missing
- **THEN** validation fails with a diagnostic before performance measurement

### Requirement: Repeatable measurements
The template SHALL separate fixed simulation ticks from presentation and report measured frame intervals with sample counts.

#### Scenario: Replay
- **WHEN** identical initial cloth states advance the same number of ticks
- **THEN** replay hashes agree across VM and native execution

#### Scenario: Rendering cost
- **WHEN** a bounded benchmark measures the character
- **THEN** warmup and readback are excluded and post-processing settings are identified
