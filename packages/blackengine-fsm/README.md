# BlackEngine-FSM

**English** | [中文](README-CN.md)

Engine-oriented deterministic finite state machine for BlackEngine. Flat transition table, priority ordering, guard expressions, timed transitions, fixed-capacity event ring queue, and state lifecycle listeners.

Part of the `BlackEngine-*` engine library family. Depends on `wang-json` (`wjson`) for resource validation.

## Features

- Flat transition table with priorities and wildcard `from` (`*`)
- Guards with flags (`!flag`, `flag_a && !flag_b` style)
- Timed transitions (`AddTimedTransition`) driven by `Update(dt)`
- Fixed-capacity event queue via `New(queueCapacity)`, `Enqueue`, `DrainEvents`
- Immediate dispatch via `Send`, query via `CanSend` / `AvailableEvents`
- `Listener` interface: `OnStateEnter`, `OnStateExit`, `OnStateTick`
- JSON machine/state manifest validation through `wjson`

## Directory Layout

```
BlackEngine-FSM/
├── wang.toml
├── src/
│   ├── Lib.wang          # runtime API (entry)
│   ├── Resources.wang    # resource validation (wjson)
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
