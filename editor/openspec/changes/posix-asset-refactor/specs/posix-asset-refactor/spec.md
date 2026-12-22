## ADDED Requirements

### Requirement: Project refactors run through a trusted argument vector
The editor SHALL reject untrusted host paths, invalid targets and simultaneous refactors before dispatch. A rename SHALL pass the verified basename and a move SHALL pass the full assets-relative destination.

#### Scenario: Rename with a leading hyphen and spaces
- **WHEN** the user renames a deeply nested asset to a valid name containing a leading hyphen, spaces and Chinese text
- **THEN** the name is a single value and the same GUID and references follow the asset

#### Scenario: Destination conflict
- **WHEN** the destination exists
- **THEN** the editor receives a failure status and diagnostics and the two assets and sidecars remain intact

### Requirement: Refactor completion owns the task lifetime
The editor SHALL continue its event loop while the work is running, protect the task from Stop and normal close, and consume the completed result exactly once.

#### Scenario: Close or stop during refactor
- **WHEN** the editor receives a stop or normal close request before collecting the result
- **THEN** it retains the worker, defers disposal and continues polling until completion


### Requirement: Explicit project launch uses the native source build
The macOS and Linux development launcher SHALL use the checked native editor and locked private fonts for a caller-selected regular project. It SHALL leave installed application selection and Windows launch behavior intact.

#### Scenario: Headless project inspection
- **WHEN** a developer uses `be editor inspect PROJECT game` for a trusted project with spaces and Chinese characters
- **THEN** the same checked editor, fonts, project working directory and engine arguments are prepared, the editor reads the requested settings without opening a window and the file remains unchanged

#### Scenario: No explicit directory or no manifest
- **WHEN** the development editor is asked to open an implicit project or a directory without a project manifest
- **THEN** the launcher rejects the request before opening a window
