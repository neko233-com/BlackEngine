## 1. Implementation
- [x] 1.1 Add bounded JSON loading and guard sampling math.
- [x] 1.2 Parse single-page atlas metadata and sample animated region quads.
- [x] 1.3 Document limits, host responsibilities and reproducible regression commands.
- [x] 1.4 Apply setup-relative offsets, scale factors, delayed starts and per-channel track overrides to bounded skeletons only. Recheck compatibility and round trips on both backends.

## 2. Verification
- [x] 2.1 Run previous and new Spine regression fixtures in the interpreter and native AOT.
- [x] 2.2 Run strict OpenSpec validation and record any failures.

2026-12-13, Windows x64: release Wang CLI initially rejected Map.Clear in native AOT. Using a fresh per-region field map passes the new ten tests on both backends, including setup-relative timelines, layered channels, round trips and legacy sampling. All 20 Spine tests passed on both backends, as did the 819-test engine suite (117 native files, no unsupported) and three standalone 25D tests. OpenSpec strict validation passed. See docs/spine43.md for commands and limits.
