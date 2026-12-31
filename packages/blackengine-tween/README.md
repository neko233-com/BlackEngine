# BlackEngine-Tween

**English** | [中文](README-CN.md)

Engine-grade pooled tween runtime built specifically for BlackEngine. Structure-of-arrays slots, a preallocated capacity, generational handles, easing functions, loop modes, owner/tag bulk kill, and completion listeners — designed for per-frame game loops without per-tween heap allocation.

Part of the `BlackEngine-*` engine library family. Depends on `wang-json` (`WangJson`) for resource validation.

## Features

- Explicitly allocated SoA `World` with opaque `int64` UIDs
- Easings `EASE_LINEAR`, `EASE_QUAD_IN/OUT/IN_OUT`, `EASE_CUBIC_IN/OUT/IN_OUT`, `EASE_BACK_OUT`, `EASE_BOUNCE_OUT`
- Loop modes `LOOP_ONCE`, `LOOP_REPEAT`, `LOOP_PINGPONG`, `LOOP_FOREVER`
- `Kill`, `KillByOwner`, `KillByTag`, `Pause`, `Resume`, `Complete`
- `Update(dt)` and fixed-step `UpdateFixed(step, count)`
- `Listener` interface: `OnTweenComplete`, `OnTweenLoop`
- JSON manifest/easing defaults validated through `WangJson`

## Directory Layout

```
BlackEngine-Tween/
├── wang.toml
├── src/
│   ├── Lib.wang          # runtime API (entry)
│   ├── Resources.wang    # resource validation (WangJson)
│   └── resources/        # default resources shipped with the library
│       ├── manifest.json
└── tests/
    ├── Tween.test.wang
    ├── Resources.test.wang
    ├── Fixture.test.wang
    └── resources/        # test-only fixtures (load from here in tests)
```

## API Overview

- `New(capacity)`, `Capacity(w)`, `ActiveCount(w)`, `PendingCompleted(w)`
- `Add(w, from, to, duration, delay, ease, loopMode, loops, owner, tag) -> handle`
- `Value(w, handle)`, `IsAlive(w, handle)`, `SlotOf(handle)`
- `SampleEase(ease, t)`, `Lerp(a, b, t)`
- `DrainCompleted(w)`

See `src/Lib.wang` for full signatures and class fields.

## Migration to 0.1.1

Only `New(capacity)` creates a pool. Capacity is at least one and may not exceed 65,536. Each World has a single writer. Workers can own independent Worlds and exchange UIDs. Pass the full positive UID from `Add` to all operations. A return value of zero signals failure. Use `SlotOf` for diagnostics only. Discard UIDs on restart or reload.

`Update(w, seconds)` returns the number of completions even if a listener drains the queue. A callback can cancel or pause a tween. Reentrant updates consume no time and newly added tweens start on the next tick. More than 1,024 repeats in a single tick produce one loop notification for the last repeat. For unlimited playback use `LOOP_REPEAT` or `LOOP_PINGPONG` with `LOOP_FOREVER` as the count.

## Resources

`src/resources/manifest.json` (library manifest) and `src/resources/default-easings.json` (default easing table). Test fixtures live separately in `tests/resources/sample-tween.json`.

## Build and Test

```bash
# run VM tests
wang test tests/Tween.test.wang
wang test tests/Resources.test.wang
wang test tests/Fixture.test.wang

# run native tests
wang test --native tests/Tween.test.wang
wang test --native tests/Resources.test.wang
wang test --native tests/Fixture.test.wang
```

Requires the Wang CLI (`wang`) and dependency fetching for `https://github.com/neko233-com/wang-json` as pinned in `wang.toml`.

## License

See `LICENSE`.

## Official Wang 1.0.11 scoped qualification

Canonical aliases only in the five existing source/test files plus official v3 WangJson branch lock pinned to 773cb30ac82968053c8108b3193bffce6f522b84. Original global atomic issuer, operation order, every assertion and JSON resource byte unchanged. Seven official semantic planner rows actually refused E_REFACTOR_GRAPH; exact reviewed protected alias spans only were applied. Strict 76 functions / 2 modules, zero diagnostics. Original 13 cases (Tween11/Resources1/Fixture1) Source VM 13/13 and native 13/13 on Mac ARM64 official Wang 1.0.11, CWANG=0.

One unchanged full WBC attempt executed 12 pass and one failure (not skipped or unsupported): `independent_workers_use_distinct_uids`, child E_WBC_TEST_CHILD with four E_WBC_COROUTINE_BLOCKING unsupported cooperative instruction CallBuiltin/38 task panics. Exact raw SHA256 936316255d9c7d213907f33367ab5cc0987b50a177e8a4ce329c1b73a08c9704, receipt 6d7c92ba324473602907f30035d1fe59cef091d7aa93646581726ed3a30f1197. Held compiler coroutine blocker; no retry, issuer rewrite, or weakened assertion. VM cooperative behavior and native uniqueness tests are not thread speed/throughput or parallel acceleration proof. No renderer, device, global platform or WBC parity claim. Independent named Source-only marker actual strict77/3, serial worlds and exact foreign handle refusal, official v3 two-row lock016c32bf ([run52883250785](https://github.com/neko233-com/BlackEngine/actions/runs/52883250785)). Immutable scoped [tween-source-v0.1.1](https://github.com/neko233-com/BlackEngine/releases/tag/tween-source-v0.1.1) freezes exact qualified branch54062c41, no post-tag runtime repeat. WBC worker defect remains held.
