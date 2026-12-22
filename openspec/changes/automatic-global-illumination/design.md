## Decisions

- **Opt-in built-in module:** `AutoGiConfigDefault` returns `enabled=false`; baking refuses disabled or invalid configurations before allocating a volume.
- **Automatic scene input:** visible `scene.Entity` meshes are transformed to world space; their triangles provide bounds, occlusion, average albedo and solid-volume tests. No authored boxes or UV2 are required.
- **Bounded uniform probe grid:** spacing derives grid dimensions; if the grid exceeds `max_probes`, spacing doubles until it fits and `degraded` is set. Triangle count is capped explicitly.
- **Day/night directional irradiance:** each probe stores six signed-axis RGB values for day and night. Direct sun and sky use shadow-mask visibility; each bounce redistributes visible neighbour energy through the scene's average albedo.
- **Sampling:** trilinear cell corners with blocked segments removed; normals combine signed axes by positive projection. Out-of-bounds, zero normal, unloaded/disabled volume or no visible corner returns `-1`.
- **References:** MagicDawn static baking (lightmap/probe/APV/shadow mask/reflection/TOD) informs the feature set; this slice is a bounded deterministic CPU volume and does not claim MagicDawn's GPU bake, UV2 atlas packing, seam stitching, dilation, encoded textures, cloud jobs or real lightmap textures.

## Risks / Trade-offs

Uniform grids can miss thin geometry at coarse spacing; callers choose smaller spacing within budget and inspect `degraded`. Occlusion tests are O(probes × triangles) and are bounded by `max_probes` and `max_triangles`. Average-albedo bounce is an approximation, not path tracing or exact radiosity.

## Higher cost-performance alternatives

MagicDawn's GPU/cloud bake, UV2/LUV editor tools, seam repair, encoded textures, shadow-mask textures, reflection cubemaps and PRT are replaced rather than copied: deterministic bounded CPU bake, automatic per-triangle shelf atlas with padding/dilation, reuse of the existing `TexturePack` compression API, shadow baked into probes/lightmaps plus `AutoGiShadowFactor`, six-axis cubemap query plus optional reflection luminance, six-axis irradiance instead of PRT, and direct opt-in consumption in `EditorRender`/`PlayerDraw`/`RenderSceneGi` instead of a separate preview window. Default rendering, Player and Editor paths remain unchanged when disabled; invalid/disabled volumes refuse before writing or clearing the target.
