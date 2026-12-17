## ADDED Requirements

### Requirement: Explicit removal of scene material
The be.scene/1 reader SHALL accept material only as the JSON boolean false on a non-empty mesh whose rgb, layer, spin and tint fields are absent.
#### Scenario: Render without material
- **WHEN** a primitive or GLB node, including ID 1, has material set to false
- **THEN** keep geometry, hierarchy and actor binding and cook white FFFFFF, layer zero, spin false and tint false, even if a cook tint was provided
#### Scenario: Existing scenes
- **WHEN** material is omitted
- **THEN** require rgb on geometry and retain all previous defaults including those for ID 1
#### Scenario: Reject conflicting declarations
- **WHEN** material is present on an empty transform, has any other value, or accompanies any of the four material fields even when null, zero or false
- **THEN** reject before replacing any usable cooked output
