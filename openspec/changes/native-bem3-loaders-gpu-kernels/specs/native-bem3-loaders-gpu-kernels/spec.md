## ADDED Requirements

### Requirement: Native host loaders decode BE2 and BEM3 identically

The Android Java, iOS Swift and Windows C++ host loaders SHALL accept chunked BEM3 up to 138674680 bytes / 1048576 triangles and produce the same validated float stream as BE2.

#### Scenario: Four-host BEM3 parity

- **WHEN** `tools/test-bem3-native.ps1` runs
- **THEN** Wang 3/3 VM+native+web, Java, Swift and Windows C++ PE32+ Wine all print parity (`fixtures=32 big=65537`) and reject invalid BEM3 versions

### Requirement: Deterministic native GPU kernel emission

Pure Wang SHALL emit VSM page-table, visibility-buffer resolve and compute GI kernels for MSL, GLSL 450 and HLSL 6 with deterministic hashes.

#### Scenario: VM, native and Kiri Windows parity

- **WHEN** `tools/test-m3-native.ps1` runs
- **THEN** `tests/NativeGpuKernels.test.wang` passes 1/1 VM+native and the Windows PE32+ harness prints `kiri-native-gpu-ok`
