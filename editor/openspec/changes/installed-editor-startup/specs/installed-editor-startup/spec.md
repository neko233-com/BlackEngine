## ADDED Requirements

### Requirement: Desktop Editor first use
The installed Editor SHALL determine its engine from its executable and open a private project without invoking development tools.

#### Scenario: First use
- **WHEN** a user starts the installed Editor without arguments and no private sample exists
- **THEN** the Editor copies the reviewed seed into that user's profile and opens the copy using the normal project loader

#### Scenario: Repeat launch
- **WHEN** the user has edited an initialized project
- **THEN** startup preserves their edits and does not refresh files from the installation

#### Scenario: Unavailable destination
- **WHEN** an unrelated folder, a link, a damaged project or an unwritable parent prevents initialization
- **THEN** startup reports the problem without replacing the existing path or falling back to editing the installation

### Requirement: Windows Full root executable
On Windows x64 Full, the Editor SHALL recognize the packaged root executable only when its deployment metadata and required files match the canonical editor installation.

#### Scenario: Root entry with verified layout
- **WHEN** the root `BlackEngine-Editor.exe`, canonical `bootstrap/windows-x64/bin/Editor.exe`, matching releases and both locations' private font files agree with the installation records
- **THEN** both entries resolve the same engine directory and user sample independently of the working directory

#### Scenario: Incomplete or inconsistent copy
- **WHEN** a renamed executable, missing file, inconsistent target or release, duplicate record, altered executable or altered private typeface fails validation
- **THEN** the root entry reports a recovery error before creating a sample and never locates another engine using the working directory

### Requirement: Workspace platform boundaries
The desktop workspace SHALL query capture and focus for the active view and report unavailable platform integrations explicitly.

#### Scenario: Release during polling
- **WHEN** polling delivers the final release after the GUI backend has cleared capture
- **THEN** the owning focused view may complete its drag without giving another window ownership

#### Scenario: Unavailable desktop integration
- **WHEN** a user requests a Windows-only integration from a different desktop
- **THEN** the editor reports the unsupported action without invoking a Windows device or dialog API
