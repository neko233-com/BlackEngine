## ADDED Requirements
### Requirement: Mobile project export
Build Settings SHALL let authors build native Android or export iOS sources from a saved 2D or 3D gameplay project.
#### Scenario: Select a format
- **WHEN** Android APK or AAB, or iOS is selected
- **THEN** explain the artifact type and local signing boundary without running the project or changing Windows graphics
#### Scenario: Explicit export
- **WHEN** an author runs Build on a supported clean project
- **THEN** dispatch only the selected format and retain its last successful path separately from all other formats
#### Scenario: Missing capability
- **WHEN** the engine is outdated, the project lacks gameplay, or edits need saving
- **THEN** no mobile export is launched
