## ADDED Requirements
### Requirement: Durable project identity
Every new project MUST have a persisted application identifier and version metadata independent of the project path and display name.
#### Scenario: Project moves
- **WHEN** a project is moved or renamed
- **THEN** rebuilding preserves its application identifier and version
#### Scenario: Invalid metadata
- **WHEN** project identity is missing, linked, ambiguous or malformed
- **THEN** packaging fails without writing to a shared default install target
### Requirement: Install and cache isolation
Platforms SHALL target the configured game identity and separate updates for different games.
#### Scenario: Coexistence
- **WHEN** two different project IDs are installed and one game is upgraded
- **THEN** both remain launchable and the unmodified game's installed files and cache are unaffected
#### Scenario: Same origin
- **WHEN** two web games share an origin
- **THEN** they do not load or replace one another's accepted update records

### Requirement: Desktop handoff
The project launcher and editor MUST surface player identity without running code on open or replacing an existing ID.
#### Scenario: Named application
- **WHEN** a developer selects a custom ID on project creation
- **THEN** the project retains that ID and the editor displays it without executing the project

### Requirement: Artifact readback
Project inspection SHALL return a compact machine-readable summary without compiling project code. Artifact verification MUST compare package identities, the configured game and baked resource bytes.
#### Scenario: A stale release
- **WHEN** verification is run with a different game version than the built packages
- **THEN** verification fails instead of reporting success based only on a matching resource digest
