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
