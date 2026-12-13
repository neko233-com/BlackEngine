## ADDED Requirements
### Requirement: Motion settings
The Inspector SHALL reject unknown presets, unpaired fields and non-integer or out-of-range strengths and retain compatibility for absent settings.
#### Scenario: Legacy data
- **WHEN** both fields are absent
- **THEN** no new methods or settings are required
#### Scenario: New game
- **WHEN** the generated prefab uses punch at power 100
- **THEN** the named animation and strength apply without changing the digit map
### Requirement: Inspector playback
The native inspector SHALL preview all seven trajectories using trusted code and retain Undo, Redo, save and reload.
#### Scenario: Paused
- **WHEN** a paused number is redrawn
- **THEN** its pose is unchanged
#### Scenario: Preview only
- **WHEN** the author changes preview time
- **THEN** no project changes are made
