## ADDED Requirements

### Requirement: Windows tool distribution
The desktop tools SHALL default to a portable ZIP and gate installer creation behind an explicit switch.

#### Scenario: Local verification
- **WHEN** a developer requests a release plan
- **THEN** the plan reports the selected product without building an archive or installing it

### Requirement: Wang asset libraries
Project tools SHALL support group-selective import of verified art and sound from Wang packages.

#### Scenario: Large package
- **WHEN** a single group is requested
- **THEN** unrelated payloads are not read and identical objects are reused

#### Scenario: Rejected update
- **WHEN** an input fails validation
- **THEN** the previously published group remains usable

### Requirement: Reusable UI and effects
Wang consumers SHALL be able to compose minimap, HUD and inventory presets and configure sprite shader effects.

#### Scenario: Visible subset
- **WHEN** the map viewport or item scroll position changes
- **THEN** a consumer can request only markers or rows in the visible range

#### Scenario: Sprite material
- **WHEN** a Windows consumer uses a valid shader preset
- **THEN** the requested effect is visible in GPU readback
