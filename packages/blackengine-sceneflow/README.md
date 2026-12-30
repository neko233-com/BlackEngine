# BlackEngine-SceneFlow

**English** | [中文](README-CN.md)

Engine scene flow runtime for BlackEngine: scene stack with `Goto` replace, `Push` overlay and `Pop`, timed out/load/in phases, busy-state rejection, deferred stack commits, events, JSON config.

Part of the `BlackEngine-*` engine library family. Depends on `wang-json` (`WangJson`) for JSON parsing and resource validation.

## Features

- Scene definitions with `LoadMs`, `OutMs`, `InMs` (`AddScene`)
- `Goto(sceneId, params)` replaces the stack after out -> load -> in phases
- `Push(sceneId, params)` appends an overlay; `Pop()` removes the top scene (root scene cannot be popped)
- `Update(dtMs)` advances phases, handles zero-duration phases in one call, returns `true` when the stack changes
- Busy transitions rejected with `LastError="busy"`; events (`enter:`, `exit:`, `resume:`, pending markers) via `DrainEvents`
- JSON loader `LoadConfig` with optional `initial` scene; default resources under `src/resources/`, test fixtures under `tests/resources/`

## Directory Layout

```
BlackEngine-SceneFlow/
├── wang.toml
├── LICENSE
├── README.md
├── README-CN.md
├── src/
│   ├── Lib.wang          # runtime API (entry)
│   ├── Resources.wang    # manifest/config validators (WangJson)
│   └── resources/        # default resources shipped with the library
│       ├── manifest.json
│       └── default-scenes.json
└── tests/
    ├── SceneFlow.test.wang
    ├── Resources.test.wang
    ├── Fixture.test.wang
    └── resources/        # test-only fixtures (never shipped as defaults)
        └── sample-scenes.json
```

## API Overview

- `New`, `AddScene`, `FindDef`, `IsBusy`, `PhaseOf`, `Depth`, `Current`, `Params`, `SceneAt`
- `Goto`, `Push`, `Pop`, `Update(flow, dtMs)`
- `DrainEvents`, `LoadConfig(flow, json)`

## Resources and Testing

- Default resources: `src/resources/manifest.json`, `src/resources/default-scenes.json`; test fixture `tests/resources/sample-scenes.json`
- Tests: `SceneFlow.test.wang` (2), `Resources.test.wang` (1), `Fixture.test.wang` (1)
- Run from the library root:

```bash
wang test tests/SceneFlow.test.wang
wang test --native tests/SceneFlow.test.wang
```

## License

See `LICENSE`.

## Wang / BlackEngine compatibility

Requires Wang **1.0.11**, declares BlackEngine **>=0.5.0**, exact v3 lock pins `WangJson` public commit `773cb30ac82968053c8108b3193bffce6f522b84`. Official Mac ARM64 stock CWANG=0 strict ownership zero (142/4 functions/modules), original three test files each Source VM/WBC/native **4/4**, exact raw receipt `d9fe62f72815dd7999f3268a74206407385e817c60d25e61538cd9788e69f442`. Scope exact mono package source only, independent installed source selector pending; no full engine/platform or physical claim.
