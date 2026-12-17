## ADDED Requirements

### Requirement: Native authoring workspace
The application SHALL distinguish scene geometry from game settings and explicitly invoke native engine tools.

#### Scenario: Open and inspect
- **WHEN** a project opens
- **THEN** show a selectable hierarchy, an interactive geometric view, an inspector, assets, console and separate game tab without running project code

#### Scenario: Build and run
- **WHEN** a user explicitly requests a test, build or play
- **THEN** route arguments to the trusted engine installation and surface output and failures

### Requirement: Guarded source changes
The CLI and workspace MUST share validated, revision-guarded edits of game settings and scene nodes.

#### Scenario: Stale writer
- **WHEN** another author changes the file during an edit
- **THEN** reject stale saves and keep the user's work available

#### Scenario: Recover an edit
- **WHEN** the user undoes or redoes a change
- **THEN** reflect the restored values in both views before a new save

### Requirement: Native Wang toolkit
The UI SHALL use Wang and a native hardware renderer with a separate platform layer.

#### Scenario: Device selection
- **WHEN** a creator searches the device list and selects an orientation
- **THEN** virtualize visible rows and apply dimensions in the requested orientation
