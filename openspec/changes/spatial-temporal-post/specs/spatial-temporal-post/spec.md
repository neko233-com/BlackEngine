## ADDED Requirements

### Requirement: Edge-preserving spatial resolve

The package SHALL provide a full-screen GLSL 1.20 fragment and a CPU reference for linear RGB and normalized depth. The spatial filter SHALL reduce the weights of high-contrast neighbors, exclude invalid or depth-incompatible samples and preserve the original center depth.

#### Scenario: Highlights before tone mapping

- **WHEN** a constant floating-point input has red 1.5 and blue 2.5 with valid depth
- **THEN** the linear resolve retains these values within the attachment precision

#### Scenario: A silhouette separates two surfaces

- **WHEN** all neighbors are farther from the center depth than the configured threshold
- **THEN** the center color and depth are preserved

#### Scenario: All filtering disabled

- **WHEN** both filter strengths are zero
- **THEN** the original center RGBA passes through unchanged

### Requirement: Motion and occlusion handling

The resolve SHALL subtract signed current-minus-previous UV velocity from the current bottom-left UV, reject out-of-bounds coordinates, depth-test each of the four history taps before interpolation, then limit the historical RGB to the current compatible neighborhood.

#### Scenario: One historical sample is occluded

- **WHEN** one positive-weight tap meets the depth threshold and every other positive-weight tap fails it
- **THEN** only the matching tap contributes to the historical color, clipped to the current bounds

#### Scenario: No previous point is available

- **WHEN** the reprojected UV lies outside the frame or all relevant historical depths are invalid
- **THEN** only the current spatial result contributes to the output

#### Scenario: Animated surface with a known previous depth

- **WHEN** the host enables the previous-depth channel of the motion texture
- **THEN** each historical tap is tested against that projected depth and an invalid projected depth disallows reuse

### Requirement: Transactional history reuse

The package SHALL allow reuse only when the previous enabled frame was committed and the camera identifier, positive dimensions and consecutive frame sequence remain valid. The host SHALL be able to explicitly reset history.

#### Scenario: Render or swap fails

- **WHEN** a frame begins without a corresponding commit and the next frame begins
- **THEN** the next frame cannot reuse historical pixels from the uncommitted frame

#### Scenario: Discontinuity

- **WHEN** a frame is skipped, filtering is disabled, the camera changes, the viewport resizes or the host resets history
- **THEN** a new successful enabled frame must be committed before reuse

### Requirement: Independent edge smoothing

The package SHALL provide a single-input spatial edge fragment for tone-mapped opaque images and a CPU function for its full-strength neighborhood weight.

#### Scenario: A diagonal edge and a straight edge

- **WHEN** the center has matching high-contrast neighbors on one side of each axis
- **THEN** the two neighbors can contribute at most 0.32 combined, while a flat area or a single straight step receives zero contribution

#### Scenario: Bypass

- **WHEN** the host sets strength to zero
- **THEN** the center RGBA passes through unchanged without a motion field or history
