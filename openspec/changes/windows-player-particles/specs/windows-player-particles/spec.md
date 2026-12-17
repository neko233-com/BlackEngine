## ADDED Requirements

### Requirement: Optional VFX1 configuration
Windows gameplay builds SHALL compile only a validated enabled assets/particles.json emitter. Missing and disabled emitters SHALL leave ordinary rendering unchanged.

#### Scenario: Invalid settings
- **WHEN** settings contain duplicates, unknown keys, invalid values, or a 2D world emitter
- **THEN** reject the build without silently rewriting the asset

### Requirement: Tick-based world and Canvas passes
The Player SHALL simulate bursts using VFX1 on logical ticks, not redraws, and draw matching instanced billboards on WGL and D3D12.

#### Scenario: World behind geometry
- **WHEN** a 3D particle is behind opaque geometry
- **THEN** reject occluded fragments without writing particle depth

#### Scenario: Canvas
- **WHEN** Canvas is selected
- **THEN** render relative to the screen center at 100 pixels per unit without scene depth or camera transforms

#### Scenario: Replay
- **WHEN** the same build and input repeat after restart
- **THEN** simulation hashes and same-backend pixel data match

#### Scenario: Sprite pause and resume
- **WHEN** the game is waiting for an upgrade, or a saved session resumes at a nonzero frame
- **THEN** advance effects only by the actual new game frames, not by paused time or pre-save history

#### Scenario: Development reload
- **WHEN** a Wang gameplay DLL replacement is accepted or rejected
- **THEN** keep the current emitter in the player and exclude its implementation from the gameplay DLL

#### Scenario: Linked players
- **WHEN** two players with the same build apply the same confirmed input sequence
- **THEN** both report the same effect tick and VFX1 state hash at corresponding synchronization points
