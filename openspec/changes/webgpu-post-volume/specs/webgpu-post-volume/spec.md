## ADDED Requirements
### Requirement: Local Web export
A dedicated Editor entry point SHALL invoke player.ps1 web in a fresh isolated folder and return the path without publishing, starting a server or replacing prior exports.
#### Scenario: Local export
- **WHEN** a trusted gameplay project is explicitly built
- **THEN** publish under build/web-<unique> only on success and reject linked paths

### Requirement: WebGPU project grading
Players SHALL apply validated build-time be.post/1 settings to the composite through native WebGPU, including after resize. Invalid settings MUST fail export.
#### Scenario: Enabled
- **WHEN** a Web 2D/3D or mini-game 2D player presents a graded frame
- **THEN** bloom, tone mapping, brightness and contrast, saturation and vignette operate in that order on the picture, excluding letterbox bars
#### Scenario: Off
- **WHEN** the volume is missing or disabled
- **THEN** no intermediate texture or post draw is created
#### Scenario: Invalid
- **WHEN** a setting violates the schema or changes during build
- **THEN** export fails before replacing output
