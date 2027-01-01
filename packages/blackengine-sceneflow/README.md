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
- Transactional JSON loader `LoadConfig`: all definitions and a required initial transition are validated before appending anything; default resources under `src/resources/`, test fixtures under `tests/resources/`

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
- Tests: `SceneFlow.test.wang` (3), `Resources.test.wang` (1), `Fixture.test.wang` (1)
- Run from the library root:

```bash
wang test tests/SceneFlow.test.wang
wang test --native tests/SceneFlow.test.wang
```

## License

See `LICENSE`.

## Wang / BlackEngine compatibility

Requires Wang **1.0.11**, declares BlackEngine **>=0.5.0**, exact v3 lock pins `WangJson` public commit `773cb30ac82968053c8108b3193bffce6f522b84`. Official Mac ARM64 stock CWANG=0 strict ownership zero (142/4 functions/modules), original three test files each Source VM/WBC/native **4/4**, exact raw receipt `d9fe62f72815dd7999f3268a74206407385e817c60d25e61538cd9788e69f442`. Scope exact mono package source only. Independently installed source from [shared mono-save-scene-v0.1.0](https://github.com/neko233-com/BlackEngine/tree/mono-save-scene-v0.1.0) at 82d85f88e62c44dadf2cd120d7e67ab40169a1e9: official Linux x64 CWANG=0 strict 166/6 zero, representative combined SaveSystem/SceneFlow Source marker, v3 lock exact and all seven raw records verified (run [52819073782](https://github.com/neko233-com/BlackEngine/actions/runs/52819073782), receipt `5cafeb4cdaa53bc5f334251eea5026586bcc51bf59ebe5620f89dac442e6e7d0`). [Component release blackengine-sceneflow-v0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/blackengine-sceneflow-v0.1.0), same source; no full engine/platform or physical claim.

Main maintenance: invalid late definitions, unknown initial scene and busy initial transition leave the scene catalog, stack and events untouched; accepted configurations retain append order and existing transition behavior. Official Mac ARM64 Wang1.0.11 CWANG=0 strict ownership (143 functions/4 modules/27 structs), affected SceneFlow (3) and sample Fixture (1) passed Source/WBC/native each 4/4 (12 executions). Resources and independent installed/other-platform verification were not rerun.
