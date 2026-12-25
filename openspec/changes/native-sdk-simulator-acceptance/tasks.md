## 1. SDK fixes

- [x] 1.1 Fix MSL/GLSL/HLSL compile errors found by Xcode metal, glslangValidator and built DXC in `src/render/NativeGpuKernels.wang`.
- [x] 1.2 Add `src/tools/NativeGpuKernelTool.wang` and `tools/test-simulator-acceptance.ps1`; install `glslang`, `vulkan-tools`, `shaderc`, `cmake`, `ninja` and build DXC v1.8.2407 on arm64 macOS.

## 2. Simulator runtime

- [x] 2.1 Add `-Posix` to `tools/windows/emit-bem3-loader.ps1`; remove debug prints from `tools/ios/Bem3.swift`.
- [x] 2.2 Compile and run Swift BEM3 on booted iOS Simulator (iPhone 17 Pro) and shared C++ BEM3 on Android emulator `emulator-5554` (arm64-v8a, API 15).

## 3. Verification

- [x] 3.1 `tools/test-simulator-acceptance.ps1`: `{"ok":true,"metal":"Apple metal version 32023.928","mslCompiled":3,"metallibBytes":15367,"glslSpirvValidated":3,"hlsl6DxilCompiled":2,"iosSimulator":"swift-bem3-ok fixtures=32 big=65537","androidEmulator":"cpp-bem3-ok fixtures=32 big=65537"}`.

## 4. External

- [ ] 4.1 Official Windows DXC verification of `visibility_resolve_hlsl6` (`Texture2D.Load` crashes locally built arm64 DXC).
- [ ] 4.2 WeChat DevTools CLI login + WeChat iOS/Android simulator preview, real-device Metal/WebGPU acceptance, Windows D3D12/WGL device acceptance.
