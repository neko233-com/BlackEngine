## ADDED Requirements

### Requirement: Native GPU kernels compile with target SDK compilers

The engine SHALL emit MSL, GLSL 450 and HLSL 6 kernels that compile with Xcode `metal`, `glslangValidator`/`spirv-val` and DXC.

#### Scenario: macOS SDK compile gate

- **WHEN** `tools/test-simulator-acceptance.ps1` runs
- **THEN** 3/3 MSL kernels compile and link into a `.metallib`, 3/3 GLSL 450 kernels produce valid SPIR-V, and 2/3 HLSL 6 kernels produce DXIL with the `Texture2D.Load` local-DXC limitation recorded

### Requirement: BEM3 decoders execute in iOS and Android simulators

The production Swift and shared C++ BEM3 decoders SHALL run on iOS Simulator and Android emulator and match BE2 fixtures plus 65537-triangle synthetic BEM3.

#### Scenario: Simulator runtime parity

- **WHEN** `tools/test-simulator-acceptance.ps1` runs
- **THEN** iOS Simulator prints `swift-bem3-ok fixtures=32 big=65537` and Android emulator prints `cpp-bem3-ok fixtures=32 big=65537`
