## ADDED Requirements
### Requirement: Inspector commands
The project toolbar SHALL accept an inspector placement without auto-executing code.
#### Scenario: Project owner registers a command
- **WHEN** the reviewed toolbar contains an inspector button or dropdown
- **THEN** registration accepts the exact lower-case placement, rejects invalid spellings and retains existing command permissions
