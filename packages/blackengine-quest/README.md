# BlackEngine-Quest

**English** | [中文](README-CN.md)

Engine quest runtime for BlackEngine: quest definitions, prerequisites, objectives with progress clamping, automatic completion, claim state, reward metadata, events, JSON config.

Part of the `BlackEngine-*` engine library family. Depends on `wang-json` (`wjson`) for JSON parsing and resource validation.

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
│   ├── Resources.wang    # manifest/config validators (wjson)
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
