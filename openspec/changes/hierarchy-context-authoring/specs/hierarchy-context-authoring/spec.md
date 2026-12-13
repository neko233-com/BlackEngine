## ADDED Requirements

### Requirement: Inline rename
The Editor SHALL show an editable name on the active hierarchy row, without changing the stable ID or writing on keystrokes.

#### Scenario: Review and commit
- **WHEN** the author presses F2 or chooses Rename on one node
- **THEN** the row displays the selected name for replacement
- **AND** Enter commits a valid draft as one undo step while Esc discards it
- **AND** only explicit save persists the edit

### Requirement: Context targets
Hierarchy commands MUST apply to their visible selection and never accidentally act on a stale row.

#### Scenario: Secondary click
- **WHEN** the author right-clicks a selected row in a multi-selection
- **THEN** the context actions preserve the selected set
- **WHEN** the row is outside the selection
- **THEN** it becomes the sole selection

#### Scenario: Creation
- **WHEN** the author opens creation on the blank hierarchy or the add button
- **THEN** cube, plane and pyramid are offered without destructive operations
- **AND** creating one selects its fresh ID and is undoable

### Requirement: Authored startup geometry reaches players
The saved gameplay project MUST retain its main graph binding and include the changed geometry in each player export.

#### Scenario: Build edited scene
- **WHEN** an author adds primitives in a gameplay project and explicitly saves it
- **THEN** Windows, Android, Web and the iOS source export contain the mesh cooked from that saved main.scene rather than the pre-edit fixture
