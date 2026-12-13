## ADDED Requirements
### Requirement: Empty transform creation
The editor SHALL create empty roots, children and parents through native menus, with Ctrl+Shift+N for a root and Ctrl+Shift+G for a parent.
#### Scenario: Group siblings
- **WHEN** one or more sibling branches are grouped
- **THEN** a new empty parent at the active branch pivot owns the branches in document order, original IDs and world transforms are preserved, and one undo restores the original document
#### Scenario: Editing names
- **WHEN** an empty transform is created
- **THEN** it is selected for inline rename and Esc cancels only the rename
#### Scenario: Incompatible group
- **WHEN** a selection crosses parent or actor boundaries or cannot be composed
- **THEN** no partial edits or history entries occur
### Requirement: No rendering side effects
The editor SHALL display transform-only nodes in Hierarchy and Inspector without a fake material, slot label, mesh or picking surface.
#### Scenario: Picking through a transform
- **WHEN** a selected empty overlaps a visible object
- **THEN** Pan mode clicking its origin picks the visible object
#### Scenario: Player export
- **WHEN** a transformed group containing real meshes is saved and packaged
- **THEN** the resulting BE2 matches the same world geometry with no empty nodes
### Requirement: Branch visibility
Scene visibility commands SHALL operate on the full branch, without expanding the selection or changing rendered game content.
#### Scenario: Isolate a collapsed empty
- **WHEN** Shift+H isolates a selected empty parent
- **THEN** all descendants including previously hidden objects become visible, and exiting isolation restores previous marks
#### Scenario: Row-only override
- **WHEN** an eye or picking control is clicked
- **THEN** it toggles the branch by default, or just the clicked row with Alt held
