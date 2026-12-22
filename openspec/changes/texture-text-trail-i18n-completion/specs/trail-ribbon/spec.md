## ADDED Requirements

### Requirement: Oriented trail ribbon
The trail ribbon SHALL extrude sampled trail points into oriented quads with a left/right vertex pair per point, miter-clamped joins, arc-length coordinates, width/color fade by life, and fixed-capacity reuse without allocating during build.

#### Scenario: Diagonal segment
- **WHEN** a trail turns from horizontal to diagonal
- **THEN** the join vertices are offset in both x and y within the configured miter clamp

#### Scenario: Deterministic PNG output
- **WHEN** the ribbon is rendered to a 96x64 image and saved
- **THEN** the PNG is non-black, byte-identical on repeated runs, and geometry matches on VM and native
