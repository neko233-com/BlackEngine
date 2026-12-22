## ADDED Requirements
### Requirement: Deterministic demo captures
The offline example SHALL capture a fixed gameplay snapshot at HD and 4K with a resolution-independent camera record.

#### Scenario: Compare the same scene
- **WHEN** the same demo is selected at 1280×720 and 3840×2160
- **THEN** both PNGs contain nonuniform opaque color at the requested dimensions and the camera and gameplay record is identical
- **AND** the rasterizer samples the target grid directly

#### Scenario: Reject unsupported capture
- **WHEN** a scene or a resolution outside the supported set is requested
- **THEN** the example rejects it before allocating a framebuffer or writing files
