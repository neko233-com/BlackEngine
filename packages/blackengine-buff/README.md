# BlackEngine-Buff

**English** | [中文](README-CN.md)

Engine buff/debuff runtime for BlackEngine: definitions, stack modes (refresh/stack/extend/ignore), duration and periodic ticks, flat/percent stat modifiers with stack scaling, dispel by category, forced removal, events, JSON config.

Part of the `BlackEngine-*` engine library family. Depends on `wang-json` (`WangJson`) for JSON parsing and resource validation.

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
│   ├── Resources.wang    # manifest/config validators (WangJson)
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

## Wang / BlackEngine compatibility

Requires Wang **1.0.11**, declares BlackEngine **>=0.5.0**; exact v3 lock pins `WangJson` public commit `773cb30ac82968053c8108b3193bffce6f522b84`. Original three test files: actual Mac ARM64 stock `CWANG=0` strict ownership zero and Source VM/WBC each **4/4**; identical source independently Linux x64 native **4/4** in [run52809193871](https://github.com/neko233-com/BlackEngine/actions/runs/52809193871), native receipt SHA256 `2aecaf474e644096ca93ae1f7d21868008955518422e01ea64e65db08c821ca3`. Immutable component [source release v0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/blackengine-buff-v0.1.0) equals `ec9158924acc19eacbaf547132a8c50c7dd5fc90`; actual six-subdir installed source consumer used the same-tree [shared selector mono-gameplay-v0.1.0](https://github.com/neko233-com/BlackEngine/tree/mono-gameplay-v0.1.0), strict266/10 zero and actual aggregate Source marker in [run52812762406](https://github.com/neko233-com/BlackEngine/actions/runs/52812762406), receipt `d7bd58b334adc27785c89320371f6b5406e807902d6779d7c365fe3ec456c37f`. Use a distinct PascalCase consumer alias (e.g. `GameTimer`, not reserved `Timer`). This is focused mono package source and shared-selector aggregate proof, not a separately repeated install under each component tag or full engine/platform qualification.
