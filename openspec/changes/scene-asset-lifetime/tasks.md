## 1. Runtime

- [x] 1.1 Add scene load, shared holds, rollback and final release to the WAL1 consumption path.
- [x] 1.2 Exercise overlapping slots, aliases, invalid selections, rollback and stale handles on VM and native.
- [x] 1.3 Read real group objects and compare VM and native AOT counts with a bounded cache.
- [x] 1.4 Document the API, scope, validation and remaining device checks.

macOS arm64, 2026-12-22. Three ownership checks passed. Six tests passed
in each mode. VM and native AOT each read five objects successfully, including
one shared WAV, failed on one missing file, released five and ended at zero
held bytes. See [reproduction steps](../../../docs/scene-assets.md).

## 2. Further qualification

- [x] 2.1 Verify the first Orbit primitive, inventory atlas, built-in glyphs and native CoreText title in an HD OpenGL probe. Three cycles, four VBOs including one rollback, nine textures, seven completion barriers. See [device evidence](../../../docs/scene-gpu.md).
- [x] 2.2 [Bounded retirement](../../../docs/scene-gpu.md#有界非阻塞退役). Five VM and native tests each. M4 GL_ARB_sync verified shared HUD, re-entry, rollback, admission limits and shutdown. Two short runs with reversed order showed mixed frame times. Keep the blocking default.
- [ ] 2.3 Qualify full characters in gameplay, context recreation and actual memory reclamation with driver telemetry.
