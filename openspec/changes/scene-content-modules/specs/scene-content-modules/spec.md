## ADDED Requirements

### Requirement: Project commands

Editor actions SHALL use the chosen project root and pinned dependencies without changing system preferences or starting a window during inspection.

#### Scenario: A saved revision changes

- **WHEN** a client submits an older expected revision
- **THEN** the operation fails and preserves the last successful file

### Requirement: Module separation

The catalogue SHALL expose independently usable dependencies and distinguish packaging constraints and missing platform support.

#### Scenario: The project selects a subset

- **WHEN** the caller asks for a package plan
- **THEN** the tool emits the requested dependency closure and reports unsupported deployment combinations

### Requirement: Headless verification

Each implementation SHALL have a focused failure case before the code change and run its affected headless checks before any GPU proof.

#### Scenario: The targeted regression fails

- **WHEN** a VM or native contract is broken
- **THEN** the next verification is restricted to the failed contract and its direct dependencies
