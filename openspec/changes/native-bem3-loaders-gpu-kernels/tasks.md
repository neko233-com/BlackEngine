## 1. Native BEM3 loaders

- [x] 1.1 Android `UpdateManifest.java` BEM3 chunk decoder + `Bem3LoaderTest.java`.
- [x] 1.2 iOS `Bem3.swift`, `Feed.swift`, `Player.swift`, `WangGame.swift`, `pack-ios.ps1`, `tools/ios/tests/bem3/main.swift`.
- [x] 1.3 Windows `emit-host.ps1` BEM3 decoder, `emit-bem3-loader.ps1`, `ci/kiri/Dockerfile.windows-x86` g++-mingw.

## 2. Native GPU kernels

- [x] 2.1 `src/render/NativeGpuKernels.wang` emits VSM page-table, visibility-buffer resolve and compute GI for MSL/GLSL450/HLSL6.
- [x] 2.2 `tests/NativeGpuKernels.test.wang`, `scripts/kiri/native-gpu-check.wang`, `tools/test-m3-native.ps1`.

## 3. Verification

- [x] 3.1 `tools/test-bem3-native.ps1`: `{"ok":true,"wang":"3/3 VM+native+web","java":"java-bem3-ok fixtures=32 big=65537","swift":"swift-bem3-ok fixtures=32 big=65537","windowsKiri":"cpp-bem3-ok fixtures=32 big=65537"}`.
- [x] 3.2 `tools/test-m3-native.ps1`: kernels 1/1 VM+native, Windows PE32+ `kiri-native-gpu-ok vsm=400393152 vb=1819390408 gi=1237548006`.

## 4. Blocked on hardware/SDK

- [ ] 4.1 Compile and execute MSL/GLSL450/HLSL6 kernels on native Metal/Vulkan/D3D12 SDKs and devices; add hardware RT BLAS/TLAS and temporal GI denoising.
