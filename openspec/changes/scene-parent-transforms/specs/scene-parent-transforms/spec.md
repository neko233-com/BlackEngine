## ADDED Requirements

### Requirement: Ordered scene parent references

A be.scene/1 node MAY name its parent by stable nonnegative signed 64-bit integer ID. Missing or null parent SHALL mean root. A child MUST belong to the active preorder branch, at most 32 edges deep.

#### Scenario: Branch closed or too deep

- **WHEN** the ID is unknown, self, future, in a closed branch, nonintegral, or would require a thirty-third edge
- **THEN** reject the scene without changing published geometry

#### Scenario: Read an authored scene

- **WHEN** an author inspects a hierarchy including parent zero
- **THEN** preserve local coordinates and parent references unless world-space output was explicitly requested

### Requirement: Compile local poses to BE2

Builds and updates SHALL resolve valid local position, yaw and scale to world TRS before primitive or GLB emission. The scale of each parent MUST match exactly on X and Z. Neither endpoint may spin and actor bindings MUST match. Composed position and yaw MUST remain within ±10000, and scale in [0.0001,10000].

#### Scenario: Parent and nested child of different mesh kinds

- **WHEN** an authored ancestor rotates and scales a local translation
- **THEN** the cooked scene MUST match the corresponding manually flattened scene, including vertex pivots and binding codes

#### Scenario: Unsafe relationship

- **WHEN** world bounds, spin, scale or actor constraints fail
- **THEN** reject the build rather than approximating the transform

#### Scenario: Existing flat scene

- **WHEN** no parent is specified
- **THEN** preserve existing geometry and per-node defaults
