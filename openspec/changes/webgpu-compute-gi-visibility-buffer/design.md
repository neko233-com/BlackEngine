## Decisions

Compute GI uses bounded deterministic Fibonacci directions and triangle soup intersection in WGSL, with 256 probes at high and 864 at ultra. Probes are GPU-resident; readback happens only in hardware verification. Shading samples the nearest probe with a world-normal bias, so GI has no CPU frame stall.

Cluster raster passes `firstInstance = slot` from the cull compute shader into `@builtin(instance_index)`, indexing `visibleIds` to write `clusterId + 1` into `r32uint` with depth test. A compute pass builds an 8x8 tile occupancy mask from the visibility buffer, and a fullscreen deferred resolve shades only occupied pixels (background discards to preserve the base scene).

## Risks / Trade-offs

This is compute ray tracing against a bounded baked triangle soup (4096 triangles, 16 rays), not a hardware RT pipeline with BLAS/TLAS or temporal denoising. Visibility-mask occupancy is produced but not yet fed back into cull skip decisions; arbitrary-depth live cluster hierarchies and native Metal/Vulkan/D3D12 paths remain open.
