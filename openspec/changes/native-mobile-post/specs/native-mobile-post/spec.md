## ADDED Requirements
### Requirement: Native gameplay grading
Android and iOS project players SHALL use validated build-time be.post/1 configuration and apply LDR grading to the composited scene and particles, before presenting.
#### Scenario: Enabled
- **WHEN** a 2D or 3D gameplay project is built with enabled settings
- **THEN** package native shaders for bloom, optional tone mapping, brightness/contrast, saturation and radial vignette, using the actual render size
#### Scenario: Missing or disabled
- **WHEN** no enabled volume is selected
- **THEN** allocate no intermediate color surface and issue no extra draw
#### Scenario: Invalid or stale
- **WHEN** a field is invalid, sources disagree in an A/B comparison or settings change during build
- **THEN** fail before publishing a replacement
### Requirement: Editor export
Mobile export SHALL stage trusted gameplay into fresh local folders with a fixed format and no install or upload.
#### Scenario: Explicit build
- **WHEN** APK, AAB or iOS is selected and export is requested
- **THEN** produce only the requested local format and return its location
