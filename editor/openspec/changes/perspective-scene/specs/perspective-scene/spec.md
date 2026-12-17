## ADDED Requirements
### Requirement: Projection and navigation
The native editor SHALL support perspective and orthographic projection without writing camera gestures into scene documents.

#### Scenario: Fly or orbit
- **WHEN** RMB rotates a perspective view
- **THEN** the eye stays fixed and movement follows the new view, while Alt-left orbits a fixed pivot

#### Scenario: Pick through a perspective camera
- **WHEN** geometry overlaps in a scissored Scene panel
- **THEN** visible and ID passes use identical perspective division and depth clipping, objects behind the camera cannot be selected, and the editable handle follows the projected pivot

#### Scenario: Switch lenses
- **WHEN** toggling projection after focusing a node
- **THEN** the pivot stays centered and the camera mode does not create an undo record

#### Scenario: Move across the grid
- **WHEN** the horizon crosses the viewport
- **THEN** ground lines remain world-anchored, bounded in density and clipped to the ground side of the horizon

#### Scenario: Adjust flight then cancel
- **WHEN** RMB is held in perspective and the wheel is scrolled
- **THEN** flight speed changes instead of zoom and Escape restores the pose and speed at gesture start

#### Scenario: Follow selection
- **WHEN** Shift+F is invoked on a selected node
- **THEN** the view follows the selection and pressing F again releases the lock
