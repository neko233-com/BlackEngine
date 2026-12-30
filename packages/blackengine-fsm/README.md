# BlackEngine-FSM

**English** | [中文](README-CN.md)

Engine-oriented deterministic finite state machine for BlackEngine. Flat transition table, priority ordering, guard expressions, timed transitions, fixed-capacity event ring queue, and state lifecycle listeners.

Part of the `BlackEngine-*` engine library family. Depends on `wang-json` (`WangJson`) for resource validation.

## Features

- Flat transition table with priorities and wildcard `from` (`*`)
- Guards with flags (`!flag`, `flag_a && !flag_b` style)
- Timed transitions (`AddTimedTransition`) driven by `Update(dt)`
- Fixed-capacity event queue via `New(queueCapacity)`, `Enqueue`, `DrainEvents`
- Immediate dispatch via `Send`, query via `CanSend` / `AvailableEvents`
- `Listener` interface: `OnStateEnter`, `OnStateExit`, `OnStateTick`
- JSON machine/state manifest validation through `WangJson`

## Directory Layout

```
BlackEngine-FSM/
├── wang.toml
├── src/
│   ├── Lib.wang          # runtime API (entry)
│   ├── Resources.wang    # resource validation (WangJson)
│   └── resources/        # default resources shipped with the library
│       ├── manifest.json
└── tests/
    ├── Fsm.test.wang
    ├── Resources.test.wang
    ├── Fixture.test.wang
    └── resources/        # test-only fixtures (load from here in tests)
```

## API Overview

- `New(queueCapacity)`, `AddState`, `RemoveState`, `HasState`
- `AddTransition(from, event, to, guard, action, priority)`, `AddTimedTransition(from, to, after, guard, action, priority)`
- `SetFlag`, `GetFlag`, `GuardPass`
- `Start`, `Send`, `Enqueue`, `Update`, `DrainEvents`, `PendingEvents`
- `LogText`

See `src/Lib.wang` for full signatures and class fields.

## Resources

`src/resources/manifest.json` and `src/resources/default-fsm.json`. Test fixtures are isolated in `tests/resources/sample-fsm.json`.

## Build and Test

```bash
# run VM tests
wang test tests/Fsm.test.wang
wang test tests/Resources.test.wang
wang test tests/Fixture.test.wang

# run native tests
wang test --native tests/Fsm.test.wang
wang test --native tests/Resources.test.wang
wang test --native tests/Fixture.test.wang
```

Requires the Wang CLI (`wang`) and dependency fetching for `https://github.com/neko233-com/wang-json` (tag `v0.1.0`).

## License

See `LICENSE`.

## Wang / BlackEngine compatibility

Requires Wang **1.0.11**, declares BlackEngine **>=0.5.0**; exact v3 lock pins `WangJson` public commit `773cb30ac82968053c8108b3193bffce6f522b84`. Original three test files: actual Mac ARM64 stock `CWANG=0` strict ownership zero and Source VM/WBC each **6/6**; identical source independently Linux x64 native **6/6** in [run52809193871](https://github.com/neko233-com/BlackEngine/actions/runs/52809193871), native receipt SHA256 `2aecaf474e644096ca93ae1f7d21868008955518422e01ea64e65db08c821ca3`. Immutable component [source release v0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/blackengine-fsm-v0.1.0) equals `ec9158924acc19eacbaf547132a8c50c7dd5fc90`; actual six-subdir installed source consumer used the same-tree [shared selector mono-gameplay-v0.1.0](https://github.com/neko233-com/BlackEngine/tree/mono-gameplay-v0.1.0), strict266/10 zero and actual aggregate Source marker in [run52812762406](https://github.com/neko233-com/BlackEngine/actions/runs/52812762406), receipt `d7bd58b334adc27785c89320371f6b5406e807902d6779d7c365fe3ec456c37f`. Use a distinct PascalCase consumer alias (e.g. `GameTimer`, not reserved `Timer`). This is focused mono package source and shared-selector aggregate proof, not a separately repeated install under each component tag or full engine/platform qualification.
