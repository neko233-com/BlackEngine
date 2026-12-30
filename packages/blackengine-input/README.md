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
- JSON config loader for contexts, bindings and initial stack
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
- Tests: Input.test.wang (4), Resources.test.wang (1), Fixture.test.wang (1)
- Run from the library root:

```bash
wang test tests/<Suite>.test.wang
wang test --native tests/<Suite>.test.wang
```

## License

See `LICENSE`.

## Wang / BlackEngine compatibility

Requires Wang **1.0.11**, declares BlackEngine **>=0.5.0**, exact v3 lock pins `WangJson` public commit `773cb30ac82968053c8108b3193bffce6f522b84`. Official Mac ARM64 stock CWANG=0 strict ownership zero (154/4 functions/modules), original three test files each Source VM/WBC/native **6/6**, exact raw receipt `a1f0ae2f88bfddce610b8aeb4e609f9d46dab206a746706f027b7a9cd5bc080f`. Scope exact mono package source only, independent installed source selector pending; no full engine/platform or physical claim.
