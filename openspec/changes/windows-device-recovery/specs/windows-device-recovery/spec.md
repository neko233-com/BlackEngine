## ADDED Requirements

### Requirement: Recover a removed graphics device
The Windows D3D12 Player SHALL restore live and staged assets from accepted bytes without restarting gameplay, changing backend or trusting replacement files.

#### Scenario: Device removed while drawing or uploading
- **WHEN** an operation detects a removed device and recreation succeeds
- **THEN** only that operation is retried once on fresh resources with the same logical IDs

#### Scenario: Retry fails
- **WHEN** the replacement device fails on retry or the rolling recovery budget is exhausted
- **THEN** the Player exits with a diagnostic and nonzero status

### Requirement: Isolate failure injection
A removal probe SHALL only be available in an explicit private D3D12 preview verification build.

#### Scenario: Shipping executable
- **WHEN** a normal build runs with probe environment variables
- **THEN** it contains no fault injector and renders normally
