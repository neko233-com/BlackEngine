## Decisions

`RayTracingAccel.wang` and `web/rt_accel.mjs` share the same deterministic longest-axis median BVH layout (48-byte node, 32-bit triangle index list). `web/rt_probe.wgsl` traverses the BVH with a bounded 24-entry stack instead of scanning all triangles; `web/temporal_gi.wgsl` applies the same neighborhood-clamped EMA as `DenoiseState.Step` (Q16 alpha), storing valid-history flag in `Probe.dir.w`.

The Editor material viewport rasterizes a UV sphere into `image.Image`, combining a copied `Texture` sample with the CPU-evaluated ShaderGraph preview and deterministic diffuse/rim shading. Save/load writes and reopens `be.shadergraph.editor/1` via `EditorDocument.Open`, preserving layout positions.

## Risks / Trade-offs

WebGPU BVH traversal is compute-based, not a hardware ray-tracing pipeline with BLAS/TLAS or raygen/SBT. Denoising is single-frame temporal EMA without motion vectors or variance-guided reprojection. Native Metal/Vulkan/D3D12 driver compilation remains blocked on platform SDKs.
