# BlackEngine-Timer

**English** | [中文](README-CN.md)

Deterministic integer-millisecond timer runtime for BlackEngine: one-shot and repeating timers, owner-scoped pause, global pause, time scale (0..1000%), pause/deactivate validation, firing events with elapsed timestamp, JSON config.

Part of the `BlackEngine-*` engine library family. Depends on `wang-json` (`WangJson`) for JSON parsing and resource validation.

## Features

- Timer entries with `Owner`, `Kind` (`once`/`repeat`), `IntervalMs`, `RemainingMs`, `FiredCount`, `Paused`, `Alive`
- `Once(owner, delayMs)`, `Repeat(owner, intervalMs, initialDelayMs)`, `Cancel`, `IsActive`, `Remaining`, `ActiveCount`, `Find`
- `Pause`, `Resume`, `SetOwnerPaused(owner, paused)`, `PauseAll`, `IsPausedAll`
- `SetTimeScale(percent)` in 0..1000; `Update(dtMs)` advances scaled time, fires due timers (repeating timers can fire multiple times in one update) and returns the number of firings
- `DrainEvents` returns `TimerEvent { TimerId, Owner, Kind, Count, AtMs }`; `ElapsedMs` tracks total scaled time
- `LoadConfig` reads `timeScalePercent` and `timers[]` (`kind`, `owner`, `delayMs`/`intervalMs`/`initialDelayMs`); validation errors via `LastError` (`invalid_json`, `not_object`, `missing_timers`, `bad_timer_kind`, `bad_delay`, `bad_interval`, `bad_scale`)

## Directory Layout

```
BlackEngine-Timer/
├── wang.toml
├── LICENSE
├── README.md
├── README-CN.md
├── src/
│   ├── Lib.wang          # runtime API (entry)
│   ├── Resources.wang    # manifest/config validators (WangJson)
│   └── resources/        # default resources shipped with the library
│       ├── manifest.json
│       └── default-timers.json
└── tests/
    ├── Timer.test.wang
    ├── Resources.test.wang
    ├── Fixture.test.wang
    └── resources/        # test-only fixtures (never shipped as defaults)
        └── sample-timers.json
```

## API Overview

- `New`, `Find`, `Once`, `Repeat`, `Cancel`, `IsActive`, `Remaining`, `ActiveCount`
- `Pause`, `Resume`, `SetOwnerPaused`, `PauseAll`, `IsPausedAll`, `SetTimeScale`
- `Update`, `DrainEvents`, `LoadConfig(box, json)

## Resources and Testing

- Default resources: `src/resources/manifest.json`, `src/resources/default-timers.json`; test fixture `tests/resources/sample-timers.json`
- Tests: `Timer.test.wang` (3), `Resources.test.wang` (1), `Fixture.test.wang` (1)
- All tests pass in both VM and native modes (`wang test` / `wang test --native`)
- Run from the library root:

```bash
wang test tests/Timer.test.wang
wang test --native tests/Timer.test.wang
```

## License

See `LICENSE`.

## Wang / BlackEngine compatibility

Requires Wang **1.0.11**, declares BlackEngine **>=0.5.0**; exact v3 lock pins `WangJson` public commit `773cb30ac82968053c8108b3193bffce6f522b84`. Original three test files: actual Mac ARM64 stock `CWANG=0` strict ownership zero and Source VM/WBC each **5/5**; identical source independently Linux x64 native **5/5** in [run52809193871](https://github.com/neko233-com/BlackEngine/actions/runs/52809193871), native receipt SHA256 `2aecaf474e644096ca93ae1f7d21868008955518422e01ea64e65db08c821ca3`. Immutable component [source release v0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/blackengine-timer-v0.1.0) equals `ec9158924acc19eacbaf547132a8c50c7dd5fc90`; actual six-subdir installed source consumer used the same-tree [shared selector mono-gameplay-v0.1.0](https://github.com/neko233-com/BlackEngine/tree/mono-gameplay-v0.1.0), strict266/10 zero and actual aggregate Source marker in [run52812762406](https://github.com/neko233-com/BlackEngine/actions/runs/52812762406), receipt `d7bd58b334adc27785c89320371f6b5406e807902d6779d7c365fe3ec456c37f`. Use a distinct PascalCase consumer alias (e.g. `GameTimer`, not reserved `Timer`). This is focused mono package source and shared-selector aggregate proof, not a separately repeated install under each component tag or full engine/platform qualification.
