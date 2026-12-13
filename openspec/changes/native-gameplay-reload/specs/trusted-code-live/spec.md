## ADDED Requirements
### Requirement: Explicit session trust
The editor SHALL launch the local code watcher only after an independent confirmation for a gameplay project, applying normal Live checks.
#### Scenario: Cancel or ordinary launch
- **WHEN** a developer opens a project, cancels consent, or chooses normal Live
- **THEN** no code watcher starts
#### Scenario: Trusted development
- **WHEN** the user confirms for a valid saved project and edits compatible Wang logic
- **THEN** the editor reports activation and keeps the same owned game window until Stop
