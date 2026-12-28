# BlackEngine-Tween

**English** | [中文](README-CN.md)

Engine-grade pooled tween runtime built specifically for BlackEngine. Structure-of-arrays slots, a preallocated capacity, generational handles, easing functions, loop modes, owner/tag bulk kill, and completion listeners — designed for per-frame game loops without per-tween heap allocation.

Part of the `BlackEngine-*` engine library family. Depends on `wang-json` (`wjson`) for resource validation.

## Features

- Preallocated SoA `World` with opaque `int64` UIDs
- Easings `EASE_LINEAR`, `EASE_QUAD_IN/OUT/IN_OUT`, `EASE_CUBIC_IN/OUT/IN_OUT`, `EASE_BACK_OUT`, `EASE_BOUNCE_OUT`
- Loop modes `LOOP_ONCE`, `LOOP_REPEAT`, `LOOP_PINGPONG`, `LOOP_FOREVER`
- `Kill`, `KillByOwner`, `KillByTag`, `Pause`, `Resume`, `Complete`
- `Update(dt)` and fixed-step `UpdateFixed(step, count)`
- `Listener` interface: `OnTweenComplete`, `OnTweenLoop`
- JSON manifest/easing defaults validated through `wjson`

## Directory Layout

```
BlackEngine-Tween/
├── wang.toml
├── src/
│   ├── Lib.wang          # runtime API (entry)
│   ├── Resources.wang    # resource validation (wjson)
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

## Resources

`src/resources/manifest.json` (library manifest) and `src/resources/default-easings.json` (default easing table). Test fixtures live separately in `tests/resources/sample-tween.json`.

## Handle and update contract

This optional package opts into pooling with `New(capacity)`. The maximum capacity is 65536. Values below one become one. For an unpooled scalar, use the engine's built-in Curve.

- Free function signatures are unchanged. Positive handles identify individual allocations within this process. Zero indicates failure. Do not persist, truncate or synthesize handles. Old encodings are incompatible. Use `SlotOf` for inspection and `IsAlive` to validate a handle against a World.
- Each World has one writer. Send UIDs back to that owner for cancellation across tasks. Exclude identity from replay comparisons. A World retains its listeners, which should avoid permanent strong references back to the World.
- Callbacks may cancel, complete or spawn. New allocations start on the next update. Nested updates return zero. Pausing in a loop callback stops at the next play's start and discards unused time. Draining completions in a callback does not change the returned completion count.
- `LOOP_ONCE` plays once. Infinite repeats report -1 plays left. If a tween crosses more than 1024 repeats in one update, only the final loop notification is delivered. Timing, direction and the endpoint account for every play. Non-finite inputs are rejected. Instant tweens complete once after their delay.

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

Requires the Wang CLI (`wang`) and dependency fetching for `https://github.com/neko233-com/wang-json` (tag `v0.1.0`).

## License

See `LICENSE`.
