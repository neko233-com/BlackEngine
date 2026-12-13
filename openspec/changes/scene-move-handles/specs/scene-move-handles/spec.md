## ADDED Requirements
### Requirement: Handle orientation
Scene SHALL expose a session-only Global / Local switch with an X shortcut for Move without changing the source document.
#### Scenario: Rotated parent
- **WHEN** an author moves a rotated child along a local axis
- **THEN** its projected direction matches its resolved orientation, and the saved position is relative to its parent, not the display offset
#### Scenario: Input isolation
- **WHEN** the user types, cuts objects, or interacts with a modal or Game
- **THEN** the X key does not switch orientation
### Requirement: Planar handles
The native Move tool SHALL support XY, XZ and YZ constrained dragging in both projections using the selected basis and a Shift-center camera plane.
#### Scenario: Two axes
- **WHEN** the pointer drags a visible planar handle
- **THEN** only the two corresponding basis components change and visually degenerate planes are not targets
#### Scenario: Snapped group
- **WHEN** a selection is moved in Local with either Ctrl or automatic snap
- **THEN** the active displacement uses relative steps before rotation and the same world delta is applied to all selected roots
#### Scenario: Transaction
- **WHEN** an author cancels, releases, saves and reopens a drag
- **THEN** cancellation restores the original, a change is undoable in one step and all four project packages reflect the saved main scene
