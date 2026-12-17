## ADDED Requirements

### Requirement: Integrated source and tools

The editor SHALL use local engine packages and SHALL explicitly fail a desktop build when private GUI inputs are missing.

#### Scenario: Fresh offline project
- **WHEN** a developer creates a 2D or 3D project from a clean catalog
- **THEN** the engine copies only verified template sources and generates independent project files without fetching a repository

#### Scenario: Missing private dependency
- **WHEN** the private GUI manifest is missing
- **THEN** the desktop build identifies the missing package and exits unsuccessfully

### Requirement: Workspace interaction

The workspace SHALL share panel geometry between drawing, picking and child player windows.

#### Scenario: Move and cancel
- **WHEN** a user drags a tab to another panel and presses Escape
- **THEN** the editor releases pointer capture without changing the saved layout

#### Scenario: Reorder viewports
- **WHEN** Scene and Game exchange positions
- **THEN** a click on the same sprite tile or projected object resolves to the same selection

### Requirement: Style rules

The editor SHALL reject invalid custom theme revisions while retaining the last valid theme.

#### Scenario: Invalid declaration
- **WHEN** a stylesheet contains an unsupported property
- **THEN** the parser rejects the sheet as a whole and reports the error

### Requirement: Process lifetime

The engine SHALL enforce time and storage bounds for Wang subprocesses.

#### Scenario: Expired command
- **WHEN** a command exceeds its deadline
- **THEN** the guard releases the owned job and removes only its released temporary directory
