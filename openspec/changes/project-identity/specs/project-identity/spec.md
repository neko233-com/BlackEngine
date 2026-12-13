## ADDED Requirements

### Requirement: Read-only identity

Editor SHALL show the current ID, version and build of an official project. Identity MUST NOT be editable by Editor or trigger any automatic execution.

#### Scenario: Read

- **WHEN** a project has valid player.settings.json
- **THEN** show its ID, version and build and enable Agent inspection without enabling patching

#### Scenario: Invalid identity

- **WHEN** the identity is absent, unsafe or malformed
- **THEN** open the existing project for editing, indicate how to initialize or repair the file, and do not manufacture a new identity
