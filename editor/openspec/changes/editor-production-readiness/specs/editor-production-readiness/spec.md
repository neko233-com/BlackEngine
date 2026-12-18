## ADDED Requirements

### Requirement: Safe working documents
The editor SHALL retain local edits on conflicts and refuse invalid or redirected inputs.

#### Scenario: Recovery after a restart
- **WHEN** the author explicitly requests recovery with matching source bytes
- **THEN** the draft becomes an undoable edit and disk data stays unchanged

#### Scenario: Conflicting changes
- **WHEN** another session has changed the draft or the original
- **THEN** automatic checkpoints cannot silently replace another writer's draft and a stale restore is refused

### Requirement: Scalable navigation
The editor SHALL reuse hierarchy and browser indexes across compatible queries.

#### Scenario: Edit then narrow the search
- **WHEN** new content invalidates an old selection or filter
- **THEN** the refreshed results match an uncached search

### Requirement: Isolated native windows
After secondary window operations the editor SHALL resume work on its primary WGL context.

#### Scenario: Close a detached window
- **WHEN** the secondary context is destroyed
- **THEN** the primary view can continue to use and release its textures
