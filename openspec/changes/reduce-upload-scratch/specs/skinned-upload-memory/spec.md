## ADDED Requirements

### Requirement: Bounded character material loading

The engine SHALL provide a sequential path that observes the same aggregate pixel and per-image constraints as independent decoding and never publishes a partial renderer.

#### Scenario: Success with multiple texture slots
- **WHEN** two slots reference one encoded source or distinct sources
- **THEN** both sampler slots are consumed in order, each decoded image is used before advancing and the total budget counts both
- **AND** headless checking validates the whole image data without opening a graphics context

#### Scenario: Corruption after an earlier valid slot
- **WHEN** a later slot fails validation or transfer
- **THEN** the failure reports its slot and no partially resident texture set escapes
- **AND** a corrected asset can be prepared again

#### Scenario: Uploading a large image
- **WHEN** a 4096 by 4096 RGBA8 texture is uploaded
- **THEN** the CPU transfer buffer is at most 2 MiB and covers the final scanline
- **AND** mesh parts in the same creation share their transfer scratch buffer
