## Decisions

Each native loader decodes BEM3 chunks into the same flat float32 stream as BE2 (21 or 120 prefix floats + 33 floats per triangle) before existing behavior/material validation, with shared bounds 138674680 bytes and 1048576 triangles. The Windows C++ harness (`emit-bem3-loader.ps1`) extracts the decoder directly from `emit-host.ps1` so there is one production source.

`NativeGpuKernels.wang` is the single Wang definition for three native shader dialects. Kernels mirror the verified WebGPU algorithms: 4-page level-1 VSM clipmap page-table lookup, r32uint visibility-buffer deferred resolve, and deterministic Fibonacci-ray triangle-soup GI probe bake.

## Risks / Trade-offs

MSL/GLSL/HLSL sources are emitted and hash-tested but not compiled by native SDKs on this macOS host (`metal` CLI, DXC and Vulkan SDK absent). Hardware RT BLAS/TLAS, temporal GI denoising and native driver readback remain blocked on platform SDKs and devices.
