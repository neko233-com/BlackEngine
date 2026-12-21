# BlackEngine-Buff

**English** | [中文](README-CN.md)

Engine buff/debuff runtime for BlackEngine: definitions, stack modes (refresh/stack/extend/ignore), duration and periodic ticks, flat/percent stat modifiers with stack scaling, dispel by category, forced removal, events, JSON config.

Part of the `BlackEngine-*` engine library family. Depends on `wang-json` (`wjson`) for JSON parsing and resource validation.

## Features

- Buff definitions with `StackMode`, `MaxStacks`, `DurationMs`, `TickMs`, `Dispelable`, category and stat modifiers (`AddBuffDef`, `AddModifier`)
- `Apply` / `Remove(force)` / `Clear` / `DispelCategory` / `HasBuff` / `GetStacks` / `InstanceCount`
- `Update(dtMs)`: expires instances, advances periodic ticks and returns the number of expired instances (events go to `DrainEvents`)
- `SumModifier(stat)`: aggregates active flat and percent modifiers scaled by stack count
- Event log via `DrainEvents` and JSON loader `LoadConfig`
- Default resources under `src/resources/`, test fixtures under `tests/resources/`

## Directory Layout

```
BlackEngine-Buff/
├── wang.toml
├── LICENSE
├── README.md
├── README-CN.md
├── src/
│   ├── Lib.wang          # runtime API (entry)
│   ├── Resources.wang    # manifest/config validators (wjson)
│   └── resources/        # default resources shipped with the library
│       ├── manifest.json
│       └── default-buffs.json
└── tests/
    ├── Buff.test.wang
    ├── Resources.test.wang
    ├── Fixture.test.wang
    └── resources/        # test-only fixtures (never shipped as defaults)
        └── sample-buffs.json
```

## API Overview

- `New`, `AddModifier`, `AddBuffDef`, `FindDef`, `FindInstance`
- `Apply`, `Remove`, `Clear`, `DispelCategory`, `HasBuff`, `GetStacks`, `InstanceCount`
- `Update`, `SumModifier`, `DrainEvents`, `LoadConfig(box, json)`

## Resources and Testing

- Default resources: `src/resources/manifest.json`, `src/resources/default-buffs.json`; test fixture `tests/resources/sample-buffs.json`
- Tests: `Buff.test.wang` (2), `Resources.test.wang` (1), `Fixture.test.wang` (1)
- Run from the library root:

```bash
wang test tests/Buff.test.wang
wang test --native tests/Buff.test.wang
```

## License

See `LICENSE`.
