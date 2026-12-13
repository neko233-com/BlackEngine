## ADDED Requirements

### Requirement: Grid and increment controls
Scene SHALL expose searchable controls and keyboard operation for automatic world-grid Move and movement, rotation and scale increments. Settings MUST NOT dirty scene or project documents.

#### Scenario: Scene shortcuts
- **WHEN** a user toggles snapping, adjusts the movement step or resets the values
- **THEN** the toolbar reflects the change and text inputs, other tabs and modal UI do not trigger Scene shortcuts

### Requirement: Gesture snapping
Handle editing MUST sample modifiers while dragging and preview the same snapped authored transform that is committed on release.

#### Scenario: Move a selection
- **WHEN** Move is dragged with Ctrl
- **THEN** the translation is incremental from the original authored position, or free if automatic snapping is already enabled
- **AND** automatic snapping without Ctrl rounds affected coordinates to the world grid without moving untouched axes
- **AND** all selected followers receive the active delta, without storing visual slot offsets

#### Scenario: Rotate or scale
- **WHEN** yaw or scale is dragged with Ctrl
- **THEN** yaw uses angular steps and scale uses a positive proportional multiplier
- **AND** cancel restores the prior state, a zero change does not create history and a valid release is one undo operation

### Requirement: Push to grid
Authors MUST be able to align selected scene positions in one atomic edit.

#### Scenario: Align
- **WHEN** the user requests all axes or a specific axis
- **THEN** round each selected authored position independently, keep unrelated values, reject invalid targets and avoid writing to disk until explicit save

#### Scenario: Publish aligned positions
- **WHEN** a project with aligned objects is saved, reopened and exported with either main or night selected
- **THEN** all four exports MUST include the same cooked main.scene with authored anchor coordinates and actor bindings
- **AND** the night variant MUST retain separate geometry for the selected group
