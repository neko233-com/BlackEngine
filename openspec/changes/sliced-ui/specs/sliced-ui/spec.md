## ADDED Requirements

### Requirement: UI nine-slice geometry
The implementation SHALL keep original corners, stretch or repeat edges and optionally omit the center.

#### Scenario: Native review
- **WHEN** a developer uses UI nine-slice geometry
- **THEN** keep original corners, stretch or repeat edges and optionally omit the center

### Requirement: Software sprite rendering
The Wang UI library SHALL draw slice regions directly into an RGB image, supporting point and alpha-aware bilinear sampling, per-pixel coverage, global opacity and clipped destination rectangles.

#### Scenario: Preserve tile phase
- **WHEN** a partly visible tiled control is drawn
- **THEN** visible pixels match cropping a complete rendering, including the partial final tile

#### Scenario: Transparent boundaries
- **WHEN** a bilinear footprint covers a colored but fully transparent texel
- **THEN** the hidden color cannot tint its opaque neighbor, and omitted centers leave the target unchanged
