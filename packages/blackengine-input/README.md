# BlackEngine-Input

**English** | [中文](README-CN.md)

Context-driven input action system for BlackEngine: context stack, multi-code action bindings, rebinding, input buffering, consume, axis helper, event log, JSON config.

Part of the `BlackEngine-*` engine library family. Depends on `wang-json` (`wjson`) for JSON parsing and resource validation.

## Features

- Context stack (`PushContext`, `PopContext`, `ActiveContexts`): topmost context overrides an action, lower contexts remain as fallback
- Multiple key/button codes per action (`Bind`, `Unbind`, `Rebind`, `BoundCode`)
- Per-frame raw input feed (`Press`, `Release`, `Update(dtMs)`)
- Buffered presses (`WasPressed`, `BufferWindowMs`, `Consume`) survive short frame gaps. A zero window allows consumption only during the press frame. Removing the final binding clears held and buffered input.
- Queries `IsDown`, `WasReleased`, 1D `Axis`; event log (`DrainEvents`)
- Transactional JSON config loader for contexts, bindings and initial stack: a failed `LoadConfig` leaves the live bindings, context stack, buffer, held state and event log unchanged apart from `LastError`. Successful loads append in the existing order.
- Default resources under `src/resources/` and test fixtures under `tests/resources/`

## Directory Layout

```
BlackEngine-Input/
├── wang.toml
├── LICENSE
├── README.md
├── README-CN.md
├── src/
│   ├── Lib.wang          # runtime API (entry)
│   ├── Resources.wang    # manifest/config validators (wjson)
│   └── resources/        # default resources shipped with the library
│       ├── manifest.json
│       └── default-*.json / default-*.md
└── tests/
    ├── <Suite>.test.wang
    ├── Resources.test.wang
    ├── Fixture.test.wang
    └── resources/        # test-only fixtures (never shipped as defaults)
```

## API Overview

- `New(bufferWindowMs)`
- `PushContext`, `PopContext`, `ActiveContexts`
- `Bind`, `Unbind`, `Rebind`, `BoundCode`
- `Press`, `Release`, `Update(dtMs)`
- `IsDown`, `WasPressed`, `WasReleased`, `Consume`, `Axis`
- `DrainEvents`, `LoadConfig(input, json)`

## Resources and Testing

- Default resources: `src/resources/manifest.json`, `src/resources/default-input.json`; test fixture `tests/resources/sample-input.json`
- Tests: Input.test.wang (5), Resources.test.wang (1), Fixture.test.wang (1)
- Run from the library root:

```bash
wang test tests/<Suite>.test.wang
wang test --native tests/<Suite>.test.wang
```

## License

See `LICENSE`.

## Wang / BlackEngine compatibility

Requires Wang **1.0.11**, declares BlackEngine **>=0.5.0**, exact v3 lock pins `WangJson` public commit `773cb30ac82968053c8108b3193bffce6f522b84`. Official Mac ARM64 stock CWANG=0 strict ownership zero (154/4 functions/modules), original three test files each Source VM/WBC/native **6/6**, exact raw receipt `a1f0ae2f88bfddce610b8aeb4e609f9d46dab206a746706f027b7a9cd5bc080f`. Scope exact mono package source only, independent installed [shared mono-input-v0.1.1](https://github.com/neko233-com/BlackEngine/tree/mono-input-v0.1.1) source at `929181898e2db59fb8043e307b3d01bf6fa482fb` passed official Linux x64 CWANG=0 strict155/5 zero and representative Source marker, exact v3 lock and seven raw records ([run52822855478](https://github.com/neko233-com/BlackEngine/actions/runs/52822855478), receipt `491a42e5db397bc107ed740008325104ddd9853a2c61515b0d672231475e55f3`); [component release blackengine-input-v0.1.1](https://github.com/neko233-com/BlackEngine/releases/tag/blackengine-input-v0.1.1); no full engine/platform or physical claim.

Main maintenance (2027-01-01): only the affected input/configuration scope was rerun with the existing exact official Wang 1.0.11 Mac ARM64 compiler, CWANG=0. Strict ownership passed (155 functions, 4 modules, 28 structs); Input.test.wang 5/5 and Fixture.test.wang 1/1 passed in each Source VM, WBC and Native mode (18/18). The new test covers rollback of a late duplicate binding and late invalid context, preserving held/buffered actions and the event journal, then a successful append. The prior Resources test was not rerun. The immutable 0.1.1 release evidence above is unchanged; no new component tag or installed-consumer/other-platform claim.
