## ADDED Requirements

### Requirement: Non-destructive scene masks
The editor SHALL allow showing, hiding and disabling Scene picking of individual flat nodes independently of the selection and game asset data.

#### Scenario: Edit an occluded object
- **WHEN** the foreground object is unpickable
- **THEN** its geometry stays visible, picks pass through it and the hierarchy can still select it for editing

#### Scenario: Hide an object
- **WHEN** the author clicks its eye or presses H with a valid scene selection
- **THEN** remove it from Scene geometry, handles and hit targets without modifying scene data, undo history, Game or player output

#### Scenario: Restore across sessions
- **WHEN** the same user reopens the same project and scene
- **THEN** restore persistent marks by stable node ID, ignoring missing IDs, and treat corrupt preference data as no marks

### Requirement: Temporary inspection
The editor SHALL allow temporarily displaying hidden objects and isolating a selection.

#### Scenario: Isolate a hidden selection
- **WHEN** Shift+H is invoked
- **THEN** show that object alone, allow temporary visibility changes and restore the prior mask and override on exit via Shift+H or the exit button

#### Scenario: Protected keyboard focus
- **WHEN** the user types H into a text or search field
- **THEN** no visibility or picking settings change

### Requirement: Reproducible mask coverage
The native regression SHALL evaluate ten distinct pick targets in visible, locked or hidden states, for both projections, and report actual GPU readbacks separately from picking scenarios.

#### Scenario: Exhaustive picking
- **WHEN** the native matrix runs over the 118098 distinct ternary state and projection pairs
- **THEN** the expected picking result for each target comes from the input state, not renderer output, with failures identifying reproducible inputs

#### Scenario: Saving after removing a marked node
- **WHEN** the author saves a scene after removing a marked node
- **THEN** remove stale saved marks from local preferences so a reused ID does not receive the deleted node's flags
