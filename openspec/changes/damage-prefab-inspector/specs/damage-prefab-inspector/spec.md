## ADDED Requirements
### Requirement: Component owner and script
A damage project SHALL expose the prefab's actual script and owner with scene selection, a way to attach the component to a different node and a drop target for project scripts.
#### Scenario: Rebind to a selected object
- **WHEN** the author selects a new owner and attaches the component
- **THEN** the draft references its stable scene ID, without replacing its transform or running code
#### Scenario: Project script
- **WHEN** a valid project Wang source is dragged to Script
- **THEN** the Inspector changes the component reference without editing source files

### Requirement: Atlas glyph mapping
The Editor SHALL support native pointer capture for dropping an atlas tile onto each of ten digit slots.
#### Scenario: Drop and persist
- **WHEN** a sprite is dropped on digit 4 and the user saves
- **THEN** reopening displays the new tile for that digit, preserving other bindings
#### Scenario: Cancel
- **WHEN** an active drag loses capture or the author presses Escape
- **THEN** no prefab mutation occurs

### Requirement: Independent history
The Inspector SHALL support undo, redo, explicit save and conflict handling without writing game settings or the scene.
#### Scenario: Recover from a conflict
- **WHEN** external edits prevent saving a draft
- **THEN** retain the draft until an explicit discard or successful save
