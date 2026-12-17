## ADDED Requirements

### Requirement: Human and headless authoring
The editor SHALL support inspection without running project code and expose reproducible diagnostics to automation.

#### Scenario: Compare an asset
- **WHEN** a creator seeks an animation, inspects a model or samples a material
- **THEN** the viewer can compare frames and the same input can be reproduced by command with explicit parameters and output hashes

#### Scenario: Change workspace
- **WHEN** a creator drags, cancels, saves and reopens a layout
- **THEN** valid pane geometry persists without modifying scene data and cancellation restores the previous layout

### Requirement: Optional game services
The runtime SHALL isolate module lifetimes and expose unsupported environments to the caller.

#### Scenario: Missing GPU or reference
- **WHEN** a requested compute backend or required component cannot be resolved
- **THEN** the caller sees a failure and unrelated services remain usable

#### Scenario: Dispatch under load
- **WHEN** subscriptions change during a notification
- **THEN** stable ordering and documented snapshot semantics hold and owners can release subscriptions

### Requirement: Versioned game data
The data pipeline SHALL reject invalid configuration before publication.

#### Scenario: Bad reload
- **WHEN** a replacement table contains conflicting identifiers, an incompatible schema or stale revision
- **THEN** readers keep the previous version and the loader reports the failure

### Requirement: Audio privacy and routing
Each input SHALL have independent lifetime, monitoring and transmission controls with bounded buffering.

#### Scenario: Multiple participants
- **WHEN** microphones and remote voices overlap music, dialogue and effects
- **THEN** the mixer preserves independent routing, clips safely and never implicitly retransmits remote audio

#### Scenario: Permission denied or revoked
- **WHEN** a capture request is denied, cancelled or disconnected
- **THEN** the affected input releases its resources and other inputs and output keep working

### Requirement: Performance and production evidence
The engine SHALL distinguish synthetic mechanism tests from end-to-end hardware validation.

#### Scenario: Long traversal
- **WHEN** the camera teleports or crosses regions under a configured budget
- **THEN** the scheduler reports queue, residency and throughput metrics and replay yields the same result

#### Scenario: Release qualification
- **WHEN** a capability is promoted to production
- **THEN** the evidence identifies build, device, backend, workload, failure behavior and remaining limitations
