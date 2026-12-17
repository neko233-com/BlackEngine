## ADDED Requirements

### Requirement: Mini-game native WebGPU
Each exported mini-game SHALL use the first host canvas and preserve ordered sprite instances without an embedded browser. WeChat SHALL prefer WebGPU and use WebGL2 when WebGPU initialization fails in automatic mode. Douyin SHALL require WebGPU. Neither target SHALL request a WebGL 1 context.

#### Scenario: WeChat lacks a usable WebGPU device
- **WHEN** the automatic WeChat player cannot acquire the device but its first canvas supports WebGL2
- **THEN** it records the failure reason and runs the WebGL2 renderer without restarting gameplay

#### Scenario: Unsupported host
- **WHEN** the host cannot initialize any allowed backend
- **THEN** startup reports a diagnostic, releases resources and never starts a gameplay loop

#### Scenario: Device lost
- **WHEN** the device is lost
- **THEN** rendering and simulation stop and the session exposes the error

### Requirement: Verifiable package
Inspection SHALL verify the selected bootstrap and all permitted renderers and require matching local PNG and RGBA8 atlas data within the package budget.

#### Scenario: Corrupted asset or backend substitution
- **WHEN** pixels or backend differ from the expected contract
- **THEN** inspection rejects the output
