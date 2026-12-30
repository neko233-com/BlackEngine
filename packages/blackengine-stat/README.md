# BlackEngine-Stat

**English** | [中文](README-CN.md)

Engine stat runtime for BlackEngine: bounded stat definitions, base values clamped to definition bounds, flat and percent modifier layers with source tracking, one-shot/removal APIs, effective value clamping, events, JSON config.

Part of the `BlackEngine-*` engine library family. Depends on `wang-json` (`WangJson`) for JSON parsing and resource validation.

## Features

- Stat definitions with `Id`, `Name`, `DefaultValue`, `MinValue`, `MaxValue`; `AddDef` rejects empty ids, invalid bounds, defaults outside bounds, duplicates (`bad_stat_def`, `duplicate_stat`)
- Base values via `SetBase` (clamped to definition bounds) and `BaseValue`
- Modifiers via `AddModifier(stat, kind, value, source)` where `kind` is `flat` or `percent`; negative modifiers are supported
- `RemoveModifier(id)`, `RemoveBySource(source)`, `ClearStatModifiers(stat)`, `ModifierCount(stat)`
- `SummaryOf(stat)` returns `Summary { Base, Flat, Percent, Value }` where `Value = clamp((Base + Flat) * (100 + Percent) / 100, Min, Max)`; `Effective(stat)` returns the clamped value
- `DrainEvents` and `LoadConfig` (`stats[]` with optional initial `modifiers[]`); errors via `LastError` (`invalid_json`, `not_object`, `missing_stats`, `bad_stat_def`, `duplicate_stat`, `unknown_stat`, `bad_kind`, `unknown_modifier`)

## Directory Layout

```
BlackEngine-Stat/
├── wang.toml
├── LICENSE
├── README.md
├── README-CN.md
├── src/
│   ├── Lib.wang          # runtime API (entry)
│   ├── Resources.wang    # manifest/config validators (WangJson)
│   └── resources/        # default resources shipped with the library
│       ├── manifest.json
│       └── default-stats.json
└── tests/
    ├── Stat.test.wang
    ├── Resources.test.wang
    ├── Fixture.test.wang
    └── resources/        # test-only fixtures (never shipped as defaults)
        └── sample-stats.json
```

## API Overview

- `New`, `AddDef`, `FindDef`, `SetBase`, `BaseValue`
- `AddModifier`, `RemoveModifier`, `RemoveBySource`, `ClearStatModifiers`, `ModifierCount`
- `SummaryOf`, `Effective`, `DrainEvents`, `LoadConfig(box, json)`

## Resources and Testing

- Default resources: `src/resources/manifest.json`, `src/resources/default-stats.json`; test fixture `tests/resources/sample-stats.json`
- Tests: `Stat.test.wang` (3), `Resources.test.wang` (1), `Fixture.test.wang` (1)
- All tests pass in both VM and native modes (`wang test` / `wang test --native`)
- Run from the library root:

```bash
wang test tests/Stat.test.wang
wang test --native tests/Stat.test.wang
```

## License

See `LICENSE`.

## Wang / BlackEngine compatibility

Requires Wang **1.0.11**, declares BlackEngine **>=0.5.0**; exact v3 lock pins `WangJson` public commit `773cb30ac82968053c8108b3193bffce6f522b84`. Original three test files: actual Mac ARM64 stock `CWANG=0` strict ownership zero and Source VM/WBC each **5/5**; identical source independently Linux x64 native **5/5** in [run52809193871](https://github.com/neko233-com/BlackEngine/actions/runs/52809193871), native receipt SHA256 `2aecaf474e644096ca93ae1f7d21868008955518422e01ea64e65db08c821ca3`. Immutable component [source release v0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/blackengine-stat-v0.1.0) equals `ec9158924acc19eacbaf547132a8c50c7dd5fc90`; actual six-subdir installed source consumer used the same-tree [shared selector mono-gameplay-v0.1.0](https://github.com/neko233-com/BlackEngine/tree/mono-gameplay-v0.1.0), strict266/10 zero and actual aggregate Source marker in [run52812762406](https://github.com/neko233-com/BlackEngine/actions/runs/52812762406), receipt `d7bd58b334adc27785c89320371f6b5406e807902d6779d7c365fe3ec456c37f`. Use a distinct PascalCase consumer alias (e.g. `GameTimer`, not reserved `Timer`). This is focused mono package source and shared-selector aggregate proof, not a separately repeated install under each component tag or full engine/platform qualification.
