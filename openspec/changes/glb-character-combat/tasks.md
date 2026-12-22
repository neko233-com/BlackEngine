## 1. Ownership

- [x] Resolve the 94 Animator and 25 Timeline diagnostics, keep sampling deterministic and verify direct callers.
- [x] Check the default compiler and targeted VM/native regressions.

## 2. Character pipeline

- [x] Implement validated import, local pose sampling, crossfade interruption and palette generation.
- [x] Generate original full-body GLB content and load it from a normal project build.
- [x] Connect the mapped actions, marker timing, sword path and weighted rendering to the native player.
- [x] Verify negative assets, a held world clock, the combo and parry paths, HD readbacks and the old tape.
- [x] Verify the shared resource preflight, GUID move, failed import, independent player and renderer lifetime.
- [x] Exercise cubic quaternion edge cases, last-step guard range, overlapping hits and shader rejection.

Evidence and limitations are recorded in [FullBody](../../../examples/ChronoArena/FullBody.md) and [SkinnedMeshRenderer](../../../packages/skinned-mesh/README.md).
