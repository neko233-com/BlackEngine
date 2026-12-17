## ADDED Requirements

### Requirement: Optional billboard renderer
The package SHALL transform VFX1 into clipped billboards without stepping the simulation.

#### Scenario: World
- **WHEN** the camera sees overlapping particles
- **THEN** apply perspective size, reject outside depth range and submit far-to-near, stable at equal depth

#### Scenario: Canvas
- **WHEN** a Canvas stream is prepared
- **THEN** apply the caller's anchor once, preserve order and disregard the camera

#### Scenario: Invalid packet
- **WHEN** a stream is invalid or contains mixed spaces
- **THEN** return failure without partially replacing a valid submission

### Requirement: Observable compositing
The software renderer and Windows native sample SHALL draw actual nonempty source-over and additive frames.

#### Scenario: Replay
- **WHEN** the sample switches spaces and restores a prior snapshot before resimulation
- **THEN** the simulation hash and same-mode frame at the same tick match, and no pixel outside the clip is touched
