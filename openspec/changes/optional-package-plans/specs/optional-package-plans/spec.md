## ADDED Requirements

### Requirement: Plan a set of optional Wang packages

The engine SHALL return an offline proposal that distinguishes direct, transitive and missing dependencies, retaining exact tags, commits and project-relative paths without changing the supplied project.

#### Scenario: A shared leaf is already pinned

- **WHEN** two requested packages rely on a compatible shared dependency
- **THEN** the proposal resolves that leaf once and respects the lock

#### Scenario: The selection is inconsistent

- **WHEN** a requested package conflicts with a pinned version, a plugin alias or an existing declaration
- **THEN** planning fails with a specific reason and the source files remain unchanged

### Requirement: Report verification boundaries

The engine SHALL distinguish the availability of local artifacts from the validity of the manifest and lock.

#### Scenario: A clean project is offline

- **WHEN** the manifest and lock agree but a cache entry is missing
- **THEN** verification reports the missing entry without attempting a download or claiming the package compiled
