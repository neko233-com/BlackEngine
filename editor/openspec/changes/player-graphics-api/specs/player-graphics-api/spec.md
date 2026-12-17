## ADDED Requirements

### Requirement: Explicit Windows player API
Build Settings SHALL default to WGL and offer D3D12 only to GPU gameplay projects. The choice MUST NOT edit project files or run code.

#### Scenario: Switch backend
- **WHEN** a user selects D3D12 and closes the panel
- **THEN** Build, Verify, Play and explicitly launched Live or Code Live request D3D12 until changed or the workspace exits

#### Scenario: Non-player task
- **WHEN** a software demo is opened or Check, Test or Replay is requested
- **THEN** no graphics backend argument is forwarded

### Requirement: Embedded backend identity
Embedded one- and two-player sessions MUST verify the requested API before launch and MUST NOT silently fall back.

#### Scenario: Mismatched preview
- **WHEN** the pinned executable is not verified for the selected backend and application
- **THEN** neither child may start

#### Scenario: Two clients
- **WHEN** a trusted build succeeds for a selected API
- **THEN** both windows and a restarted slot use that same verified executable
