## ADDED Requirements

### Requirement: Mini-game native WebGPU
Each exported mini-game SHALL require the first platform canvas with WebGPU, a working adapter and device, and render ordered sprite instances with WGSL without WebGL or an embedded browser.

#### Scenario: Unsupported host
- **WHEN** the host lacks a usable GPU or webgpu canvas
- **THEN** startup reports a diagnostic, releases resources and never starts a gameplay loop

#### Scenario: Device lost
- **WHEN** the device is lost
- **THEN** rendering and simulation stop and the session exposes the error

### Requirement: Verifiable package
Inspection SHALL verify the WebGPU bootstrap and renderer and require matching local PNG and RGBA8 atlas data within the package budget.

#### Scenario: Corrupted asset or backend substitution
- **WHEN** pixels or backend differ from the expected contract
- **THEN** inspection rejects the output
