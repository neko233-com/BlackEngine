## ADDED Requirements
### Requirement: Component context actions
The scene Inspector SHALL provide searchable Reset, Copy and Paste actions on Transform and base color and per-property operations on local position, Y rotation and scale.
#### Scenario: Folded component
- **WHEN** the user opens the component overflow or right-clicks a folded header
- **THEN** keyboard, search and pointer navigation work without changing the fold or selection; Escape cancels
#### Scenario: Typed snapshot
- **WHEN** a user copies the active object's transform and later pastes it on a property
- **THEN** only the matching local field is applied; unrelated clipboard types cannot paste
### Requirement: Atomic local edits
Component edits MUST preserve identity, hierarchy, actor, active state, unrelated fields and independent clipboard and selection state.
#### Scenario: Multi-selection
- **WHEN** Reset or Paste is applied to several nodes
- **THEN** one undo restores all selected values and redo reapplies them; no-op changes do not dirty the scene
#### Scenario: Invalid operation
- **WHEN** a candidate is invalid, a target is missing, or an external revision supersedes the scene
- **THEN** the stale action cannot partly apply or overwrite the external scene
#### Scenario: Project build
- **WHEN** the user explicitly saves edited local values and builds a 3D gameplay project
- **THEN** the packaged main scene reflects their resolved transforms and colors

### Requirement: Window-local component order
The Inspector SHALL allow reordering visible Transform and Material headers in an unfiltered view. Display order MUST remain local to the window and MUST NOT mutate the scene, runtime order or undo history.
#### Scenario: Reorder by grip
- **WHEN** a user drags either grip to the other component title or grip and releases the primary button
- **THEN** the indicated insertion changes the display order and keyboard traversal of eligible fields, keeping Name first when present
#### Scenario: Invalidated gesture
- **WHEN** the user cancels, drops outside the target, loses focus or capture, resizes the window or the scene revision changes before release
- **THEN** the order is preserved and the gesture ends without a scene edit
#### Scenario: Component ownership
- **WHEN** components are reordered
- **THEN** Transform remains mandatory and Material retains its existing permission checks and undoable add and remove actions
