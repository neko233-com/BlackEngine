# BlackEngine-Quest

**English** | [中文](README-CN.md)

Engine quest runtime for BlackEngine: quest definitions, prerequisites, objectives with progress clamping, automatic completion, claim state, reward metadata, events, JSON config.

Part of the `BlackEngine-*` engine library family. Depends on `wang-json` (`WangJson`) for JSON parsing and resource validation.

## Features

- Quest definitions with objectives, prerequisites and reward metadata (`AddQuest`)
- State machine: `locked` -> `active` -> `completed` -> `claimed` (`Status`, `IsActive`, `IsCompleted`, `IsClaimed`)
- `Start` checks prerequisite completion; `AddProgress` clamps to target and auto-completes when all objectives reach target
- `Claim`, `ProgressOf`, `RewardCount`, `RewardAt`
- Event log (`start:`, `progress:`, `complete:`, `claim:`) via `DrainEvents` and JSON loader `LoadConfig`
- Default resources under `src/resources/`, test fixtures under `tests/resources/`

## Directory Layout

```
BlackEngine-Quest/
├── wang.toml
├── LICENSE
├── README.md
├── README-CN.md
├── src/
│   ├── Lib.wang          # runtime API (entry)
│   ├── Resources.wang    # manifest/config validators (WangJson)
│   └── resources/        # default resources shipped with the library
│       ├── manifest.json
│       └── default-quests.json
└── tests/
    ├── Quest.test.wang
    ├── Resources.test.wang
    ├── Fixture.test.wang
    └── resources/        # test-only fixtures (never shipped as defaults)
        └── sample-quests.json
```

## API Overview

- `New`, `AddQuest`, `FindDef`, `FindState`
- `Status`, `IsActive`, `IsCompleted`, `IsClaimed`, `Start`, `ProgressOf`, `AddProgress`
- `Claim`, `RewardCount`, `RewardAt`, `DrainEvents`, `LoadConfig(box, json)`

## Resources and Testing

- Default resources: `src/resources/manifest.json`, `src/resources/default-quests.json`; test fixture `tests/resources/sample-quests.json`
- Tests: `Quest.test.wang` (2), `Resources.test.wang` (1), `Fixture.test.wang` (1)
- Run from the library root:

```bash
wang test tests/Quest.test.wang
wang test --native tests/Quest.test.wang
```

## License

See `LICENSE`.

## Scoped canonical qualification

Official Wang1.0.11 Mac ARM64 CWANG=0 strict ownership zero (140 functions/4 modules), exact original 4 cases each Source/WBC/native including resource fixtures; no skip/unsupported. Canonical `WangJson` alias with actual v3 immutable branch `773cb30ac82968053c8108b3193bffce6f522b84`, offline lock unchanged. Original resource JSON and test literals preserved. Aggregate four-package source receipt `3c5e0a00ffe160fcf6c6291fcb4de42d76f2d0675d1ac37d9d8914be4809f484`. Independent exact named four-package graph actual strict266/8 and representative Source marker [run52841444734](https://github.com/neko233-com/BlackEngine/actions/runs/52841444734), shared selector `mono-narrative-locale-v0.1.0` exact same source, lock `cd68ffa2e87c3e0c0b17ae2ddab3094c21a7b5528c7e2a64f010c27a64347276`, qualification `8d230cc4f884eeabc5935b497b054c0e1ce638ee9c2913ede70f451cea344cd8`. [Scoped Quest0.1.0 source](https://github.com/neko233-com/BlackEngine/releases/tag/blackengine-quest-v0.1.0); same-source shared installed proof, no separate tagged runtime repeat or GUI/renderer/Full claim.
