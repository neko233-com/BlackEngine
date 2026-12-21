# BlackEngine-Tween

**English** | [中文](README-CN.md)

Engine-grade pooled tween runtime built specifically for BlackEngine. Structure-of-arrays slots, a preallocated capacity, generational handles, easing functions, loop modes, owner/tag bulk kill, and completion listeners — designed for per-frame game loops without per-tween heap allocation.

Part of the `BlackEngine-*` engine library family. Depends on `wang-json` (`wjson`) for resource validation.

## Features

- Preallocated SoA `World` with generational `int64` handles (`slot * 1048576 + gen`)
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
