## ADDED Requirements

### Requirement: Editor entry isolation
Only an explicitly requested editor entry SHALL run from the project Editor folder.

#### Scenario: Invoke
- **WHEN** a trusted user requests a valid command
- **THEN** resolve its Wang source under Editor/Commands and run using the trusted Wang CLI, never a project-provided shell command
