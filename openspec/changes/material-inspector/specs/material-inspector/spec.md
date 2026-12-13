## ADDED Requirements

### Requirement: Material bindings
The Inspector SHALL expose base color, texture layer, spin and tint on renderable 3D scene selections.
#### Scenario: Mapped texture
- **WHEN** a user opens the layer picker
- **THEN** Off and the validated default graph's numbered textures are searchable by name, and Escape cancels without changing the scene
#### Scenario: Missing graph or stale mapping
- **WHEN** the selected layer cannot be verified or its mapping changes during selection
- **THEN** no unverified texture assignment is committed
#### Scenario: Mixed values
- **WHEN** a selection includes differing values
- **THEN** the Inspector marks differences, a single change affects just the selected field on those objects in one undo, and no-op edits do not dirty the scene
#### Scenario: Ineligible node
- **WHEN** the selection includes an empty node, or spin would involve a parent or child
- **THEN** the unsupported operation is not applied to any selected object
#### Scenario: Assignment from Project
- **WHEN** a user selects a unique mapped texture in Project
- **THEN** explicit assignment applies that layer to the current scene selection, while selection alone, duplicate mappings and stale catalog entries do not change the scene
#### Scenario: Texture preview
- **WHEN** switching between 1×, 2× and 4× repetition of the source image
- **THEN** the Inspector shows the changed tiling without modifying the scene, graph or source
#### Scenario: Persisted material
- **WHEN** the artist saves a scene, reopens it and builds the project
- **THEN** all changed properties keep their effective values in the scene and cooked geometry
