## ADDED Requirements

### Requirement: Deterministic vegetation patches

The package SHALL generate bounded placements using a local seed, stable tile coordinates, editable species, terrain, density and exclusion cells.

#### Scenario: Reload after an exclusion edit

- **WHEN** one cell is masked and the same tile is regenerated
- **THEN** the excluded cell is empty and unchanged candidates keep their identities and positions

#### Scenario: Reject over-budget patches

- **WHEN** eligible instances exceed the caller's budget
- **THEN** generation reports an error without publishing a partial patch

#### Scenario: Uneven terrain

- **WHEN** a species encounters steep or out-of-range terrain
- **THEN** those samples are rejected and accepted roots use the sampled elevation

### Requirement: Reuse stable render groups

The package SHALL group visible placement indices by species and distance level with hysteresis. Optional six-plane frustum culling SHALL retain intersecting bounds.

#### Scenario: Distance jitter

- **WHEN** the camera moves across a nominal threshold but remains inside the previous band's exit margin
- **THEN** the instance stays in that band until it crosses the far edge of the margin

#### Scenario: Camera rejection and return

- **WHEN** the instance leaves the frustum and returns
- **THEN** its identity and distance state persist and no stale batch is counted

### Requirement: Animate anchored foliage

The SDK SHALL provide a Y-up marine preset and deterministic tip displacements from caller-supplied time and flow.

#### Scenario: Replay water currents

- **WHEN** a caller reapplies the same time and flow after advancing
- **THEN** tip offsets repeat and root positions never change
