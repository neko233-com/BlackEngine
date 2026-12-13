## ADDED Requirements
### Requirement: Damage prefab staging
A trusted project build SHALL stage a deterministic adapter from the opted-in demo2d prefab and its selected project component, without writing to project sources.
#### Scenario: Authored active object
- **WHEN** a project provides a valid damage prefab, binding and matching Wang script on an active object
- **THEN** the player stage uses the selected script, node ID, ten atlas tiles, tint, size, lifetime and enabled flag
#### Scenario: Hidden by hierarchy
- **WHEN** an object or ancestor is inactive
- **THEN** the effective enabled flag is false, but dependency validation still runs
#### Scenario: Incomplete or malformed project
- **WHEN** the prefab or marker is missing its partner, a path is linked, or a field is duplicate, out of range, unknown or malformed
- **THEN** reject the candidate and do not replace project files
#### Scenario: Unmodified template
- **WHEN** both marker and prefab are absent
- **THEN** leave project staging unchanged

### Requirement: Source fingerprint
The development reload gate SHALL include the generated factory used for compilation.
#### Scenario: New prefab settings
- **WHEN** authored parameters change the factory
- **THEN** require a new session rather than restoring a stale pool and keep the project and fresh stage fingerprints consistent
