## Why

Native Windows C++, Android Java and iOS Swift host loaders only accepted BE2, and native Metal/Vulkan/D3D12 shading algorithms had no single deterministic source aligned with the WebGPU VSM / visibility buffer / compute GI cores.

## What Changes

- Add BEM3 chunked decoding to `tools/android/UpdateManifest.java`, `tools/ios/Bem3.swift` (+ `Feed.swift`, `Player.swift`, `WangGame.swift`, `pack-ios.ps1`), and `tools/windows/emit-host.ps1` (+ `ci/kiri/Dockerfile.windows-x86` g++-mingw).
- Add `src/render/NativeGpuKernels.wang` emitting VSM page-table receiver, visibility-buffer resolve and compute ray-traced GI probe kernels to MSL (Metal), GLSL 450 (Vulkan) and HLSL 6 (D3D12).
- Add `tests/NativeGpuKernels.test.wang`, `scripts/kiri/native-gpu-check.wang`, `tools/windows/emit-bem3-loader.ps1`, `tools/test-bem3-native.ps1`, `tools/test-m3-native.ps1`.

## Capabilities

### New Capabilities

- `native-bem3-loaders-gpu-kernels` covers native BEM3 host loaders and deterministic native GPU kernel emission.

## Impact

BE2 remains supported unchanged. Native GPU driver compilation requires platform SDKs (Xcode `metal`, DXC, Vulkan SDK) and real devices; this change does not claim native driver or hardware execution.
