## ADDED Requirements
### Requirement: Windows backend selection
The Windows build tools SHALL resolve a backend by operation and reject unavailable, incompatible or unknown backend requests without silently falling back.

#### Scenario: Existing package
- **WHEN** a package build does not request a backend
- **THEN** the existing Windows WGL package path is used

#### Scenario: Unsupported request
- **WHEN** an unregistered API version is requested, or a readback-only device is requested for a package
- **THEN** the operation fails before staging or installation

### Requirement: Real D3D12 hardware readback
The explicit D3D12 diagnostic SHALL submit a draw on hardware and require completion and pixel evidence, without software emulation or changing the Windows release backend.

#### Scenario: Hardware validation
- **WHEN** running the hardware diagnostic
- **THEN** adapter identity, fence completion and a nonuniform drawn triangle are verified and absence of a usable hardware adapter is a failure

#### Scenario: Authored scene
- **WHEN** requesting a static 3D scene readback
- **THEN** the normal project graph and BE2 cooker feed a depth-tested hardware draw with a saved image and content digest, without executing project scripts
