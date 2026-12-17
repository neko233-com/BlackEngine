## ADDED Requirements

### Requirement: Deterministic player behavior

Players SHALL support a bounded authored state machine with primary and secondary actions, 60 Hz timed transitions, angular velocity, vertical offset and tint. Native players MUST execute transitions through Wang AOT. No remote executable content is allowed.

#### Scenario: Player input

- **WHEN** a user activates the primary or secondary action on a scene with a behavior table
- **THEN** transition according to the current row, keep phase continuous and render the new outputs without requiring scene reload

#### Scenario: Timed transitions

- **WHEN** one advance crosses several deadlines
- **THEN** the result matches advancing the same number of individual ticks including phase wrap and exact expiry

### Requirement: Live migration

Each activated scene SHALL preserve active state ID, age and phase for a matching machine key and retained ID. Activation MUST use the table in the same verified generation as the geometry.

#### Scenario: Rebind active state

- **WHEN** a new table changes the initial state, active color and lift but keeps the active ID and key
- **THEN** the player remains in its current state and uses the new outputs in the same process

#### Scenario: New state space

- **WHEN** the key changes, active ID disappears or an offline player starts cold
- **THEN** start at the new initial ID with zero age and phase

#### Scenario: Rejected update

- **WHEN** a candidate has invalid numbers, ordering, padding, targets, deadlines or missing geometry
- **THEN** refuse it before committing, retaining the last good scene and behavior

### Requirement: Targeted authoring

The scene reader MUST reject duplicate JSON properties and provide a compact state query without dumping geometry or unrelated nodes.

#### Scenario: Inspect a single state

- **WHEN** reading a specific ID before editing
- **THEN** report its authored fields, incoming edges, machine key and initial state, or explicitly fail for an unknown ID

#### Scenario: Live save

- **WHEN** an active state is edited on disk, including an invalid intermediate transition
- **THEN** the running player must keep its last valid state, recook only the corrected scene, show the updated action and recover its original pose on restoration

### Requirement: Authored player probes

Verification SHALL distinguish reference fixtures from user-authored scenes, including stationary initial states. It MUST NOT require the reference scene's palette, cues, triangles or animation from a custom build.

#### Scenario: Stationary geometry

- **WHEN** a valid stationary one-object scene is visible in a native player
- **THEN** verify native submission and visible non-background output, without requiring five colors or animation; reference probes still check their expected animation, inputs and pixel changes
