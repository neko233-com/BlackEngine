## 1. Increments

- [x] 1.1 Compile a user graph and reject invalid edits without replacing the active pass list.
- [x] 1.2 Verify stable ordering, liveness, compatible aliasing, budgets, execution failure and cleanup.
- [x] 1.3 Expose configurable pass data and callbacks through an optional SRP package.
- [x] 1.4 Check real depth queries and camera invalidation. Exercise delayed and unavailable results with a controlled query provider.
- [x] 1.5 Verify spatial filtering, motion reprojection and history rejection with small independent inputs.
- [x] 1.6 Run the original Tidal Garden scene and compare final offscreen pixels with controlled variants.

## 2. Headless compiler checks

macOS Apple M4. Wang Release SHA-256 `DDB5D058041CF9B4A0AD36F05790B3DF0F9F921CE8D64C1FB5475DEB7E77829F`. All seven files passed `check --ownership`. Each mode passed 19 tests with no skips or unsupported tests. See the package guides for exact commands.

| Package | Selected tests | VM | Native |
| --- | --- | ---: | ---: |
| [RenderGraph](../../../packages/BlackEngine-RenderGraph/README.md) | Schedule, Execute, BackBuffer, Presentation | 13 | 13 |
| [SRP](../../../packages/BlackEngine-SRP/README.md) | Scriptable | 2 | 2 |
| [Occlusion](../../../packages/BlackEngine-Occlusion/README.md) | Visibility, GpuApi | 4 | 4 |

## 3. Separate graphics evidence

The [M4 Tidal Garden proof](../../../examples/TidalGarden/README.md) used a native 1920×1080 offscreen surface. Initial, wing and resolved RGBA readback CRC32 values were 1314952685, 1773944022 and 331827225. Initial and post-cut occlusion comparisons matched full draws. The three-second pose matched the initial pose. Ten shell material submissions were avoided across the comparison set.

The three transient RGBA16F targets and one persistent history used 66355200 bytes of color storage, with four allocations, four successful API deletes, zero pool copies and seven exchanges including two calibration exchanges. Depth, the final RGBA8 proof surface and driver overhead are excluded. See [post-processing checks](../spatial-temporal-post/tasks.md) for per-pixel comparisons. The headless compiler checks did not rerun this GPU sample. Physical presentation, sustained performance, actual VRAM reclamation and other hosts remain unverified.
