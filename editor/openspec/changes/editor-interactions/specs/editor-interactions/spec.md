## ADDED Requirements

### Requirement: Familiar desktop focus
The editor SHALL scope keyboard input to the active pane and indicate the active tab and selection.

#### Scenario: Pan, orbit and zoom a large viewport
- **WHEN** the author changes zoom and pans the origin beyond the Scene view
- **THEN** the grid spans the entire visible projected plane, is anchored in world space, is clipped to Scene and has bounded line density

#### Scenario: Select visible geometry and navigate
- **WHEN** the user clicks a visible mesh or holds right mouse for navigation with WASD or QE
- **THEN** mesh selection is reflected in Hierarchy and Inspector, while navigation moves only the view

#### Scenario: Project single click
- **WHEN** the user single-clicks a Project file or folder
- **THEN** the item is selected without opening text or entering a directory; supported images may display a read-only Inspector preview. Double-click or Enter opens the item.

#### Scenario: Expand a view
- **WHEN** the author double-clicks Scene or Game or invokes Shift+Space outside text entry
- **THEN** the viewport fills the workspace and toggling again restores the layout

#### Scenario: Launch and restore
- **WHEN** the user opens the editor from the Hub, executable or Start shortcut
- **THEN** the first visible application window is maximized in the Windows work area with the ordinary title bar and Restore button; restoring does not immediately maximize it again

#### Scenario: Diagnostics
- **WHEN** the author selects and filters console messages
- **THEN** the view displays counts and details and only newly arriving errors may trigger the enabled Error Pause action

#### Scenario: Structure
- **WHEN** the user creates, duplicates, renames or removes a node
- **THEN** unaffected IDs stay fixed, undo restores the previous document and only explicit save writes the changes

#### Scenario: Navigate
- **WHEN** the author filters or navigates the hierarchy and switches panes
- **THEN** typing does not trigger scene tools and selection follows the visible results

#### Scenario: Inspect
- **WHEN** an author changes one position or scale axis and confirms it
- **THEN** the other components remain intact and undo restores the previous document

#### Scenario: Browse
- **WHEN** a folder is clicked once then opened
- **THEN** selection precedes navigation and the author can navigate back using the keyboard

#### Scenario: Manipulate
- **WHEN** a user drags a transform handle
- **THEN** the preview constrains motion to the selected axis and cancellation discards the preview

### Requirement: Project-owned toolbar
The editor SHALL display project buttons only when contributed by the current project. It MUST NOT execute extension code on open.

#### Scenario: Opt-in tools
- **WHEN** a project registers left, right, menu and hidden commands
- **THEN** each visible command appears in its requested area or overflow menu, hidden commands are not offered, and running project code requires confirmation

#### Scenario: Fresh project
- **WHEN** a new project has no toolbar registration
- **THEN** no project-specific buttons or empty slots are added to the host

### Requirement: Main scene document
The editor SHALL use the declared assets/main.scene document for new projects.

#### Scenario: Edit and save
- **WHEN** the author saves a transform
- **THEN** the editor writes the declared scene without creating a second legacy document
