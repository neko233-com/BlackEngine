## ADDED Requirements

### Requirement: Reuse verified gameplay archives

The build SHALL retain its compiler, dependency graph and staged input fingerprints and verify the cached image and pack before generating the current inventory.

#### Scenario: Unchanged project

- **WHEN** an unchanged project is packaged again with a valid cached archive
- **THEN** the build skips archive compilation and publishes the same verified module set

#### Scenario: Changed or damaged input

- **WHEN** a reachable file changes or a cached image no longer matches its fingerprint
- **THEN** the build regenerates the archive before publication and preserves any distinct existing output

### Requirement: Measure cache hits in isolation

The focused benchmark SHALL use a bounded lease and report sample counts, elapsed wall times and the compiler fingerprint.

#### Scenario: Profiling a project

- **WHEN** the focused benchmark finishes
- **THEN** its artifacts are released without deleting the user's prior cache entries or changing the project
