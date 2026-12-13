## ADDED Requirements
### Requirement: Workspace frame replay
The Editor SHALL test production panel layout and event dispatch offscreen without a hidden window, global input injection, or a live project.
#### Scenario: Reach an action
- **WHEN** a test clicks the displayed location of a named control
- **THEN** the GUI resolves the topmost hit by client coordinates and the test checks the resulting Editor state
#### Scenario: Inspect a frame
- **WHEN** a supported layout is drawn
- **THEN** the run records the client dimensions, primitives and hit rectangles with the original panel offsets
#### Scenario: Focus and rollback
- **WHEN** a user changes panels or cancels a drag
- **THEN** navigation is independent of document undo and canceled changes are not saved
#### Scenario: Reference panels
- **WHEN** split mode is active
- **THEN** Project and Console remain reachable beside a dock overflow menu, and preview statistics do not resize the render area
#### Scenario: Mesh selection
- **WHEN** the replay clicks an unoccluded primitive at its projected screen position
- **THEN** the selection and Inspector reflect the picked object
