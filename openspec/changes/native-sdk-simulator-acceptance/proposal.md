## Why

Native GPU kernels were only emitted/hash-tested and native BEM3 loaders lacked simulator execution evidence. The host had Xcode.app with metal CLI available via DEVELOPER_DIR, Android SDK/NDK/emulator, and iOS Simulator.

## What Changes

- Fix three real compiler errors found by native SDKs in `NativeGpuKernels.wang`: Metal `[[position]]`/struct syntax, GLSL `sampler2D` vs `sampler2DShadow`, and HLSL entry semantics.
- Add `src/tools/NativeGpuKernelTool.wang` to emit all 9 MSL/GLSL450/HLSL6 kernels and `tools/test-simulator-acceptance.ps1` to compile MSL with Xcode `metal`/`metallib`, GLSL with `glslangValidator`/`spirv-val`, HLSL with locally built DXC, and run BEM3 decoders in iOS Simulator (Swift arm64) and Android emulator (NDK arm64).
- Add `-Posix` mode to `tools/windows/emit-bem3-loader.ps1` for the Android NDK harness; remove debug prints from `tools/ios/Bem3.swift`.

## Capabilities

### New Capabilities

- `native-sdk-simulator-acceptance` closes native shader compilation and simulator BEM3 runtime acceptance on macOS.

## Impact

All 9 kernels compile on target compilers (3/3 MSL, 3/3 GLSL/SPIR-V, 3/3 HLSL/DXIL + DXC SPIR-V). WeChat DevTools login and real-device acceptances remain external.
