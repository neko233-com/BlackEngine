## ADDED Requirements

### Requirement: Explicit skill example
The generator MUST create only new projects with a vendored framework, playable 3D session and local tests, without changing the ordinary template.

#### Scenario: Existing project
- **WHEN** the target already exists
- **THEN** generation fails without overwriting it

### Requirement: Per-instance fixed-step skills
The project MUST handle each simulation tick independently using Framework233 input and skill bindings, preserving the player mask, pose layout, normal movement, camera and pickup on press before displacement.

#### Scenario: Tap and charge
- **WHEN** cast is held for 1–8 ticks and released at spawn
- **THEN** the avatar hops without horizontal displacement
- **WHEN** cast is held for at least 24 ticks at spawn and released
- **THEN** the avatar advances 1.92 units once without collecting a destination target until another press

#### Scenario: Ordered command
- **WHEN** down, right and cast are pressed in order within 30 ticks
- **THEN** the last press adds 2.40 units along X, subject to arena bounds

#### Scenario: Reset and redraw
- **WHEN** reset is sampled
- **THEN** pose, pickups and skill history reset for this instance only
- **WHEN** the renderer requests a zero-tick frame
- **THEN** no input or time is consumed

### Requirement: Reproducible player matrix
Verification MUST distinguish parameterized input scenarios from independent device or installation tests and must not count steps or pixel reads as cases.

#### Scenario: Equivalent exported games
- **WHEN** running the speed × hold length × held movement × released movement matrix through an exported portable native ABI and a Web release
- **THEN** each case is checked against expected movement, charge, jump and pickup state with a reproducible case ID
- **AND** mismatches or truncation fail the run
