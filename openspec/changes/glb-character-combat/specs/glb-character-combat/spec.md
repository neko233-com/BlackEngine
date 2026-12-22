## ADDED Requirements

### Requirement: Own animation state
Animator SHALL pass the default compiler's ownership checker and preserve deterministic playback, including interruption.

#### Scenario: Retain a public snapshot
- **WHEN** a caller keeps a sampled pose and advances the controller
- **THEN** the snapshot SHALL remain independent of the next frame

### Requirement: Import and sample an animated skin
The runtime SHALL validate and sample supported self-contained glTF 2.0 skins independently of the order of nodes and joints.

#### Scenario: Parent transforms and bind matrices
- **WHEN** an actor samples a pose
- **THEN** the runtime SHALL compose the local transforms in parent order and apply the inverse bind of each palette joint
- **AND** the runtime SHALL isolate the pose from other actors

#### Scenario: Reject invalid data
- **WHEN** links form a cycle, a vertex references an invalid joint, a required take is missing or key times are invalid
- **THEN** the loader or player SHALL report an error without displaying a partial character

### Requirement: Use accepted actions to animate combat
The native player SHALL render the imported character at HD, including a moving stance, three cuts, dodge, parry, riposte and blended returns.

#### Scenario: Stop, queue and resume
- **WHEN** the player buffers a cancel during hit stop
- **THEN** the skeleton and event count SHALL remain fixed until the combat clock advances
- **AND** the incoming pose SHALL start from the currently displayed local pose
- **AND** the original 480-tick replay SHALL keep its previous hash

#### Scenario: Leave guard range at contact
- **WHEN** a defender steps outside the attack radius on the last guard step
- **THEN** the attacker SHALL display the missed strike at contact and the defender SHALL receive no successful parry

#### Scenario: Overlapping hits
- **WHEN** a buffered attack lands while the attacker still shows an earlier hit
- **THEN** both characters SHALL retain their own hit cues

### Requirement: Reuse a validated character
The CLI and native player SHALL share skin preparation and reject invalid resources before drawing.

#### Scenario: Invalid replacement
- **WHEN** a GLB fails its expected content digest or the replacement shader has an incompatible joint array
- **THEN** the replacement SHALL fail without destroying the installed resource

#### Scenario: Draw across joint palette limits
- **WHEN** the same character is redrawn with a smaller valid joint limit
- **THEN** batches SHALL preserve all weighted vertices and produce matching pixels
- **AND** rendering SHALL leave the simulation and playback clocks unchanged
