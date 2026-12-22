## ADDED Requirements

### Requirement: Build and inventory the selected module closure

The player build SHALL resolve required module references, honor explicit preservation and reject conflicts before publishing. The shipped inventory SHALL reflect verified compiled modules.

#### Scenario: Optional features omitted

- **WHEN** high stripping omits an optional feature
- **THEN** the archive cannot contain that feature and the inventory records the exclusion and reason

#### Scenario: A required feature is disabled

- **WHEN** a retained module requires an excluded module
- **THEN** selection fails and the previous valid build remains available

### Requirement: Check compatibility against the installed base

The compatibility gate SHALL reject updates using unavailable modules, conflicting project or platform identity, or incomplete executable evidence.

#### Scenario: Reuse of a stripped module

- **WHEN** an update imports a feature omitted from the base inventory
- **THEN** preflight rejects the update before activation

### Requirement: Validate the artifact and isolate the old loader

The build SHALL preserve required host entry points, verify the gameplay inventory read back from the target artifact and avoid implicit loading of legacy sidecars by a normal Player.

#### Scenario: Windows gameplay has a second entry

- **WHEN** a Windows project includes a Duo entry and a policy is initialized
- **THEN** the generated graph retains both player roots and excludes the Windows-only root on other targets

#### Scenario: Final files differ from the verified input

- **WHEN** a module receipt is missing, duplicated, damaged or belongs to another target
- **THEN** publication fails without activating the candidate
