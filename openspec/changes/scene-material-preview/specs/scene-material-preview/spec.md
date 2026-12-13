## ADDED Requirements

### Requirement: Static material preview
Both native 3D editing views SHALL apply the active scene's resolved texture layer, tint and directional lighting to visible meshes without playing the project.

#### Scenario: Edit and navigate
- **WHEN** the author changes a layer, disables it, undoes or reopens the scene
- **THEN** both views reflect the current values, repeating projected details with alpha coverage and no automatic spin
- **AND** picking, visibility masks and outlines remain independent of texture and lighting

#### Scenario: Missing inputs
- **WHEN** a loaded layer becomes invalid or exceeds the preview budget
- **THEN** stale detail is removed and the editor indicates the preview limitation without changing the asset

#### Scenario: Resource lifetime
- **WHEN** an unchanged scene is repainted or the window closes
- **THEN** redraws reuse decoded layers and shutdown releases all preview textures and shader resources before destroying the GL context
