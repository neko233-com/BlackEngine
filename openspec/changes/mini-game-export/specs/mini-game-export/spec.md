## ADDED Requirements
### Requirement: Export real 2D gameplay
The builder SHALL generate an IDE project for WeChat or Douyin from an explicitly selected supported 2D project, without a browser fallback.
#### Scenario: Package gameplay
- **WHEN** a local gameplay project is exported
- **THEN** game.js starts the selected platform host with the compiled Wang session and references a local atlas and audio clips
- **AND** game.json reflects the project's orientation and the main scene is packaged
#### Scenario: Local preview
- **WHEN** no platform application ID is configured
- **THEN** no account ID is fabricated and the result identifies a local-only export
#### Scenario: Unsupported profile
- **WHEN** the builder receives a different template or an enabled particle emitter
- **THEN** it reports an error without publishing a partial project

### Requirement: Publish a bounded package
Export SHALL use a fresh private stage, check code and asset references, and publish only the validated files in a single rename.
#### Scenario: Existing output or unsafe inputs
- **WHEN** the requested destination exists, a required file is linked, or the generated package exceeds the budget
- **THEN** fail without replacing existing files or modifying project inputs
#### Scenario: Repeated exports
- **WHEN** the Editor builds twice with default output
- **THEN** both exports have independent directories under the project build folder
