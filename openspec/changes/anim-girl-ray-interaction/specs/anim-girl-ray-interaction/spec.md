## ADDED Requirements

### Requirement: Geometry based lighting and interaction
The player SHALL combine ray-traced visibility on the character with real-time studio ray intersections and allow orbit and zoom.

#### Scenario: Character hit
- **WHEN** the user clicks a visible part of the animated character
- **THEN** the nearest hit selects a localized line projected near that character

#### Scenario: Camera drag
- **WHEN** the pointer is dragged to rotate the camera
- **THEN** releasing it does not trigger dialogue

#### Scenario: Close-up playback
- **WHEN** a user starts the interaction Timeline
- **THEN** the camera approaches the character and dialogue cues advance with playback, supporting pause and replay

### Requirement: File-backed FBX access
The asset library SHALL permit a 100 GiB file envelope using 64-bit addressing and bounded reads.

#### Scenario: High offsets
- **WHEN** a wide node lies above the 32-bit address range
- **THEN** the section decoder handles the original offset without allocating the preceding bytes

#### Scenario: Invalid windows
- **WHEN** a range exceeds the source file or a section exceeds the decode budget
- **THEN** the reader reports an error before allocating that section
