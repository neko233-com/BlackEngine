## ADDED Requirements
### Requirement: Native Windows backend selection
The Windows package builder SHALL emit a single requested graphics API and preserve default WGL delivery and the existing Wang gameplay and resource protocols.

#### Scenario: Opt-in D3D12 player
- **WHEN** packaging a Windows gameplay project with the D3D12 backend
- **THEN** the PE and MSI use hardware DXGI presentation and native code without OpenGL or browser fallback, and the probe verifies the selected API

#### Scenario: Existing project
- **WHEN** packaging without an explicit graphics backend
- **THEN** the original WGL path and verification still work

#### Scenario: Offline shaders
- **WHEN** packaging for D3D12
- **THEN** both native shader stages are compiled at build time, packaged as DXBC resources and loaded without a direct dependency on a runtime shader compiler

### Requirement: Graphics behavior
D3D12 SHALL use hardware depth testing for BE2, layered materials for BE3 and instanced, alpha-blended 2D sprite draws for the sprite pipeline.

#### Scenario: Gameplay advances
- **WHEN** a probe supplies fixed input ticks
- **THEN** frame capture returns the expected dimensions and orientation and reflects actual gameplay motion

#### Scenario: Change resource generation
- **WHEN** a valid replacement becomes available and a corrupt replacement is then attempted
- **THEN** the valid generation renders and a failed update does not partially replace live resources

#### Scenario: Window size changes
- **WHEN** the client area changes or is minimized and restored
- **THEN** the player presents at the new positive dimensions without creating a zero-sized back buffer

#### Scenario: Pixel centers lie on a sprite texel boundary
- **WHEN** floating point interpolation rounds the texture coordinate just below an integer
- **THEN** all sprite shader targets resolve the tie to the higher texel within 1/8192 texel and clamp to the selected tile
