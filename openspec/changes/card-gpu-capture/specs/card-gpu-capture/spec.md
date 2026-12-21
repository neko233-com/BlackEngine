## ADDED Requirements

### Requirement: GPU portrait capture
The HandWindow sample SHALL render directly at requested dimensions in an offscreen framebuffer and save the result as a top-down RGBA8 PNG.

#### Scenario: Pixel grid
- **WHEN** the caller draws one-pixel detail at portrait HD or 4K
- **THEN** the PNG has the requested dimensions, correct top and bottom colors and distinct neighboring pixels

#### Scenario: Live window restoration
- **WHEN** the offscreen pass ends
- **THEN** the caller can draw in the original window using the prior framebuffer and window dimensions

#### Scenario: Opaque frame sequence
- **WHEN** the caller supplies one preview buffer for consecutive renders at the same resolution
- **THEN** each export contains the latest resolved RGB samples and alpha 255

### Requirement: Fixed HD live rendering
The native sample SHALL reuse a 720 by 1280 color texture and depth attachment on a smaller display and present into the input-fit rectangle entirely on the GPU.

#### Scenario: Reduction on a smaller window
- **WHEN** a 720 by 1280 pass is shown at 360 by 640
- **THEN** alternating red and blue one-pixel stripes are filtered together, the corners remain upright and the viewport is letterboxed

#### Scenario: Live target lifecycle
- **WHEN** the application reuses the target and then releases it
- **THEN** the framebuffer ID stays stable across frames, and its color, depth and framebuffer names are deleted on release
