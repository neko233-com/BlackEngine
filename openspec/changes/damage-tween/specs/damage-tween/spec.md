## ADDED Requirements
### Requirement: Motion settings
The player staging script SHALL reject unknown presets, unpaired fields and non-integer or out-of-range strengths and retain compatibility for absent settings.
#### Scenario: Legacy data
- **WHEN** both fields are absent
- **THEN** no new methods or settings are required
#### Scenario: New game
- **WHEN** the generated prefab uses punch at power 100
- **THEN** the named animation and strength apply without changing the digit map
### Requirement: Deterministic playback
The component SHALL sample all seven trajectories using simulation ticks, bounded storage, reusable poses and the existing glyph batch.
#### Scenario: Paused
- **WHEN** a paused number is redrawn
- **THEN** its pose is unchanged
#### Scenario: Simultaneous damage
- **WHEN** two hits share a tick
- **THEN** each number retains its original value and independently sampled pose
