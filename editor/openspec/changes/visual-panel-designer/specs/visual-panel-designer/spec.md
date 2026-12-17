## ADDED Requirements

### Requirement: Isolated panel editing
The editor SHALL offer bilingual edits, page management, drag reordering, command bindings and bounded undo and redo within a session.

#### Scenario: Cancel an in-progress drag
- **WHEN** the user presses Escape while dragging a layer
- **THEN** capture ends and the original document order remains unchanged

#### Scenario: Invalid field
- **WHEN** the user saves an empty required caption
- **THEN** the field remains editable and the previous valid document stays on disk

### Requirement: Safe preview
The editor SHALL use the active theme and responsive extension layout for both preview widths without executing preview commands.

#### Scenario: Select a preview button
- **WHEN** a user clicks a preview button that normally opens the console
- **THEN** the designer selects the button and keeps the current workspace active

### Requirement: Explicit publication
The editor SHALL write only the validated project manifest on explicit save and detect changes to the expected original.

#### Scenario: Concurrent save
- **WHEN** another editor changes the manifest before saving the draft
- **THEN** the operation preserves both the external version on disk and the unsaved draft in memory

#### Scenario: First save
- **WHEN** a user saves a draft based on the built-in pages in a project without a manifest
- **THEN** the file is created without overwriting an existing file and can be reopened

### Requirement: Audio snapshot page
The editor SHALL insert a page with the selected F8 block's track peaks, source and talker counts, transport counters and device errors in one undoable edit.

#### Scenario: Missing report
- **WHEN** no audio block has been loaded
- **THEN** every reading displays a dash and no device is opened

#### Scenario: Available report
- **WHEN** the designer renders the preset after loading a validated report
- **THEN** the master left and right peaks agree with the selected block and the preview cannot reload it
