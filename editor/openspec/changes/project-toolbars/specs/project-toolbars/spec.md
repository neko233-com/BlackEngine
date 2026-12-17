## ADDED Requirements

### Requirement: Project extension points
Authors SHALL register bilingual, ordered toolbar actions from a separate Wang package without modifying the Editor binary.

#### Scenario: Install an extension
- **WHEN** an author publishes a valid toolbar
- **THEN** show its commands with the native toolbar and searchable command palette, keeping the same order and not running any Wang code on open

#### Scenario: Unsafe or invalid command
- **WHEN** the snapshot is malformed or requests arbitrary paths
- **THEN** keep the last valid commands and never execute the invalid request

#### Scenario: Run a business handler
- **WHEN** the user clicks a custom Wang action
- **THEN** display its actual path and require explicit confirmation before executing the fixed project entry

### Requirement: Test services
The Editor SHALL expose independent opt-in feed and synchronization services via the Tools menu.

#### Scenario: Run two clients
- **WHEN** both tools are enabled
- **THEN** keep them running independently until disabled or until the editor exits
