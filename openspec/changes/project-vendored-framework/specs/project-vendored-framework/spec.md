## ADDED Requirements
### Requirement: Opt-in source dependencies
The project gameplay staging path SHALL resolve an explicitly installed fw source package for GPU player builds without making it a built-in engine dependency.

#### Scenario: Source copy
- **WHEN** a trusted project imports fw from the supported project-relative vendor path
- **THEN** compile the local copy with isolated manifests and do not depend on a sibling package or a network fetch

#### Scenario: Unsupported reference
- **WHEN** the fw mapping is ambiguous, external, linked or structurally unsafe
- **THEN** reject staging without executing package hooks

#### Scenario: No dependency
- **WHEN** the project does not declare fw
- **THEN** do not modify the stage manifest or bundle an unsolicited framework

### Requirement: Playable examples
The integration SHALL demonstrate an observable project-level input remap in 2D and 3D without changing the default template controls.

#### Scenario: Controls
- **WHEN** moving left or right in the optional mirrored sample
- **THEN** reverse horizontal motion but preserve opposed, vertical, action and reset inputs
