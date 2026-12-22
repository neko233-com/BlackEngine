## ADDED Requirements

### Requirement: Modern desktop project paths
The engine SHALL preserve valid project-relative file names across import, rename, GUID lookup and package selection beyond the historical 260-character limit, subject to the filesystem and a 4096-unit UTF-16 project budget. Windows application builds SHALL opt into long paths without altering machine policy.

#### Scenario: Deep project tree
- **WHEN** an asset in a deep directory is renamed or moved with its sidecar
- **THEN** its existing GUID still resolves to the physical file and the former path is absent

#### Scenario: Unrepresentable or unsafe path
- **WHEN** a component, sidecar or variant exceeds its own budget or violates traversal and link checks
- **THEN** the operation fails before overwriting the valid asset or rewriting the reference

#### Scenario: Rename and move through the Project prompt
- **WHEN** the user renames a deeply nested asset with F2 and then moves it from Project
- **THEN** the editor SHALL pass the validated same-directory filename for rename and the full project-relative path for move
- **AND** both operations SHALL preserve spaces and Unicode characters without splitting the target argument

#### Scenario: POSIX refactor cannot start
- **WHEN** the macOS or Linux editor lacks a trusted launcher-supplied pwsh path or a refactor is already running
- **THEN** the editor SHALL reject the new operation without dispatching another script

#### Scenario: Linux metadata is unavailable
- **WHEN** Linux cannot provide the required statx fields for a path
- **THEN** the editor SHALL distinguish the failure from a missing file before allowing creation

#### Scenario: Windows verification
- **WHEN** Windows binaries are built
- **THEN** the embedded opt-in and real Windows file operations are reported independently
