## Decisions

`BPQ1:<rollout>:<defaultID>:<tier>[:<overrides>]` keeps the default graph ID at index 2 like BPK2/3/4, so the existing BPK2 dependency resolution and ECDSA signing domain are reused unchanged. Overrides are bounded integers matching `PerformanceProfile.OverrideIssue`, max 8 pairs, canonical sorted on publish. Applying a live override changes only presentation scale and canvas diagnostics, never ticks or gameplay state.

`VisibilityBuffer.maskBuffer` is allocated once and kept stable across resizes because `VirtualGeometryPipeline`'s cull bind group references it; its first-frame contents are 1 (conservative), then the mask compute pass writes actual tile occupancy consumed by the next frame's cull shader through projected AABB tile rects.

`buildLiveClusters` partitions actual BE2/BEM3 VBO triangles into 3 spatial LOD levels with geometric error bounds and a flat VGG1-compatible vertex/index buffer. Camera rays are recovered by inverting the scene's column-major VP matrix.

## Risks / Trade-offs

Tile-mask culling uses previous-frame occupancy (one-frame latency) and conservatively skips clipping when any AABB corner is behind the camera. Live cluster count is capped at 1024 source triangles × 3 levels; larger scenes still render their base VBO.
