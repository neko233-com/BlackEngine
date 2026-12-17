## ADDED Requirements
### Requirement: Whole branches are atomic
Hierarchy commands SHALL process descendants in document order exactly once including collapsed, filtered and overlapped selections.
#### Scenario: Duplicating a nested parent
- **WHEN** Ctrl+D is pressed on a parent and its child
- **THEN** one complete duplicate subtree follows the parent, with fresh IDs and remapped inner links, and its root is selected
#### Scenario: Deleting a folded branch
- **WHEN** the parent alone is deleted
- **THEN** descendants are removed in the same transaction or the entire delete is refused if the scene would be empty
### Requirement: Explicit transform policy on paste
The editor SHALL support copied snapshots and staged cuts as children of the active target with a local or world policy, independently of OS text paste.
#### Scenario: Keep local
- **WHEN** Ctrl+Shift+V pastes a branch as a child
- **THEN** its local transform tokens remain intact and the target supplies the new parent pose
#### Scenario: Keep world
- **WHEN** the world option pastes a child copied from a different transformed parent
- **THEN** the editor converts the captured pose to the destination frame and retains the world pose of the entire branch
#### Scenario: Cut into own subtree
- **WHEN** a cut target is the source or any descendant
- **THEN** no document, selection, clipboard or history changes occur
#### Scenario: Snapshot outlives selection
- **WHEN** a copied source is changed or deleted before paste
- **THEN** the old content is pasted with fresh IDs or the entire operation fails if it is not valid in the destination
#### Scenario: Input ownership
- **WHEN** a text field owns focus
- **THEN** the hierarchy shortcut cannot consume its paste command
