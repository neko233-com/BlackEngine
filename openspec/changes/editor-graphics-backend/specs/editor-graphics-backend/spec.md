## ADDED Requirements

### Requirement: Explicit backend in preview
The project preview and live launch bridges SHALL forward the selected Windows graphics backend to the player builder, with WGL as the default.

#### Scenario: Supported project
- **WHEN** building, verifying, playing or launching Live on a gameplay project
- **THEN** the requested backend must be present in the resulting executable with no cross-backend fallback

#### Scenario: Unsupported invocation
- **WHEN** a backend is requested for unrelated template actions, a software template or a supplied Live binary
- **THEN** the request is refused instead of silently ignored

### Requirement: Backend-specific Duo preflight
The capability check SHALL verify the actual preview backend in addition to the executable digest and application ID.

#### Scenario: Stale build
- **WHEN** the requested backend differs from the built one
- **THEN** preflight fails before starting a player

#### Scenario: Local dual accounts
- **WHEN** two hardware D3D12 accounts start together
- **THEN** both emit D3D12 hardware evidence and recover their respective progress without sharing updates
