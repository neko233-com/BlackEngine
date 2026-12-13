## ADDED Requirements

### Requirement: Explicit IDE document requests
With external routing enabled, the Project view SHALL emit an eligible relative document path only after validated activation and SHALL NOT decode that document for inline text preview.

#### Scenario: Selecting a script
- **WHEN** the user clicks once on a Wang script or navigates to it with arrow keys
- **THEN** only the selection changes and neither a text preview nor an external request is created

#### Scenario: Activating a document
- **WHEN** the user double-clicks or presses Enter on an IDE-supported document with a valid path, link count and current length
- **THEN** the browser provides the workspace with a single relative path and no preview lines

#### Scenario: Invalid file
- **WHEN** a file fails the existing directory, link, type or size consistency checks
- **THEN** the browser signals failure and emits no external request

### Requirement: Narrow Project navigation
The Project dock SHALL remain usable at 228 to 400 client pixels wide, with hit targets inside the translated pane and no dependence on a permanent tree column.

#### Scenario: Switching folders
- **WHEN** the user opens the compact tree and chooses a folder
- **THEN** that directory's full-width virtual file list replaces the tree and exposes search, parent navigation and file sizes

#### Scenario: Navigating a translated list
- **WHEN** the user selects a search result in a right-hand Project panel
- **THEN** the translated hit maps to the same filtered entry as keyboard navigation
