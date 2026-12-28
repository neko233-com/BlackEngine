# BlackEngine-Tween

**English** | [中文](README-CN.md)

Engine-grade pooled tween runtime built specifically for BlackEngine. Structure-of-arrays slots, a preallocated capacity, generational handles, easing functions, loop modes, owner/tag bulk kill, and completion listeners — designed for per-frame game loops without per-tween heap allocation.

Part of the `BlackEngine-*` engine library family. Depends on `wang-json` (`wjson`) for resource validation.

## Features

- Explicitly allocated SoA `World` with opaque `int64` UIDs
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
