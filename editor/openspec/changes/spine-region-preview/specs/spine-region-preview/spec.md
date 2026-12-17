## ADDED Requirements
### Requirement: Explicit rig preview
The native editor SHALL load a selected local Spine 4.3 region rig only on explicit preview, preserving normal document activation.
#### Scenario: Selection
- **WHEN** a user single clicks a .spine.json
- **THEN** selection changes without decoding the document or running project code
#### Scenario: Inspect
- **WHEN** preview is requested on a supported local rig
- **THEN** show a navigable bone list, clip selection, time controls and an animated rig without opening another process
#### Scenario: Missing or invalid sources
- **WHEN** the atlas is absent, or a file cannot be trusted or decoded
- **THEN** show a bones-only indication or diagnostic and never reuse stale texture data
### Requirement: Region views
World and Canvas SHALL use the same animation pose, atlas regions and tint and require no user project source changes.
#### Scenario: View switch
- **WHEN** switching a paused pose between world and UI
- **THEN** retain animation time and draw with perspective or orthographic projection respectively
#### Scenario: Package
- **WHEN** the Windows Editor is packaged
- **THEN** include only the required engine sources with matching hashes and reproduce the executable from the packaged snapshot
