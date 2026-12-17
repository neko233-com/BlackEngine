## ADDED Requirements
### Requirement: Quiet solo Play
The Editor SHALL enable local code and asset watching by default for trusted solo gameplay Play, without persistent Live controls on the toolbar or preview.
#### Scenario: Explicit start
- **WHEN** the user confirms the first Play of a reviewed gameplay project
- **THEN** the editor starts the docked watcher with the selected backend and subsequent Play in this open project requires no separate switch
#### Scenario: No trust
- **WHEN** a project is merely opened or the prompt dismissed
- **THEN** no code watcher runs
#### Scenario: Player ownership
- **WHEN** an incomplete, malformed, unrelated or stale player PID is reported
- **THEN** the editor does not attach to an unrelated window
### Requirement: Clean replacement
Updates SHALL verify the package and ensure the old Editor exits normally before any actual MSI replacement.
#### Scenario: Busy editor
- **WHEN** a running instance cannot be safely closed
- **THEN** installation aborts before file replacement
#### Scenario: Relaunch
- **WHEN** an authorized update succeeds
- **THEN** the sole running instance matches the installed binary and project
