## ADDED Requirements

### Requirement: Synchronized object selection
The Editor SHALL use stable IDs for a single selection set shared between Scene, Hierarchy and Inspector.

#### Scenario: Extend and toggle
- **WHEN** Ctrl-clicking objects in either pane or Shift-selecting a range in Hierarchy
- **THEN** toggle individual membership or select the inclusive visible range, marking members in both panes without changing the document

#### Scenario: Filter and focus
- **WHEN** Ctrl+A is used on filtered Hierarchy rows
- **THEN** select exactly those rows; text fields and other panes never use that shortcut to select objects

#### Scenario: Scene-only masks
- **WHEN** an author hides, disables picking for or isolates a group
- **THEN** affect the set without changing the scene document or Game geometry; leaving isolation restores prior visibility

### Requirement: Atomic group authoring
The Inspector SHALL distinguish mixed field values and the Editor SHALL change the whole group or none.

#### Scenario: Change one property
- **WHEN** editing one axis with multiple objects selected
- **THEN** apply just that axis, preserve the others, do not commit untouched mixed fields, and allow one undo to restore all values

#### Scenario: Structural changes
- **WHEN** duplicating or deleting multiple objects
- **THEN** validate one candidate, reject empty or oversized scenes, select the new copies or a surviving neighbor and record one undoable change

#### Scenario: Manipulate multiple selection
- **WHEN** dragging the active member's translation, yaw or scale handle
- **THEN** preview translation by the same delta, yaw by the same angle and scale by proportional factors about each local origin, without accumulating preview changes, then commit one change on release or restore all objects on cancellation or invalid input
