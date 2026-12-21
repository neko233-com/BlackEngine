# BlackEngine-Damage

**English** | [中文](README-CN.md)

Engine damage calculation for BlackEngine: physical, magical and true damage; crit scaling; defense and resistance mitigation; percentage and flat block; configurable rules and JSON config.

Part of the `BlackEngine-*` engine library family. Depends on `wang-json` (`wjson`) for JSON parsing and resource validation.

## Features

- Damage pipeline: crit bonus -> type mitigation -> block -> final clamp at zero
- Kinds: `physical` mitigates with `afterCrit * DefenseScale / (DefenseScale + Defense)`; `magical` mitigates with `afterCrit * (100 - ResistPercent) / 100`; `true` ignores defense, resistance and block
- Crit: when `Critical` is true, `CritBonus = Raw * CritPercent / 100` and `AfterCrit = Raw + CritBonus`; negative `CritPercent` (−100..) can weaken crits
- Block (physical/magical only): `Blocked = min(AfterMitigation, AfterMitigation * BlockPercent / 100 + BlockFlat)`
- `Calculate(box, Request) -> Result { Kind, Raw, Critical, CritBonus, AfterCrit, AfterMitigation, Mitigated, Blocked, Final }` and `Quick(...)` convenience entry
- Rules: `DefenseScale` (>0), `MaxResistPercent` (0..100), `MaxCritPercent` (>=0), `MaxBlockPercent` (0..100); request validation errors `bad_raw`, `bad_kind`, `bad_crit`, `bad_defense`, `bad_resist`, `bad_block`; `LoadConfig` errors `invalid_json`, `not_object`, `missing_rules`, `bad_defense_scale`, `bad_max_resist`, `bad_max_crit`, `bad_max_block`

## Directory Layout

```
BlackEngine-Damage/
├── wang.toml
├── LICENSE
├── README.md
├── README-CN.md
├── src/
│   ├── Lib.wang          # runtime API (entry)
│   ├── Resources.wang    # manifest/config validators (wjson)
│   └── resources/        # default resources shipped with the library
│       ├── manifest.json
│       └── default-rules.json
└── tests/
    ├── Damage.test.wang
    ├── Resources.test.wang
    ├── Fixture.test.wang
    └── resources/        # test-only fixtures (never shipped as defaults)
        └── sample-damage.json
```

## API Overview

- `New`, `Calculate`, `Quick`, `LoadConfig(box, json)`
- `Classes: `Rules`, `Request`, `Result`, `Box`

## Resources and Testing

- Default resources: `src/resources/manifest.json`, `src/resources/default-rules.json`; test fixture `tests/resources/sample-damage.json`
- Tests: `Damage.test.wang` (3), `Resources.test.wang` (1), `Fixture.test.wang` (1)
- All tests pass in both VM and native modes (`wang test` / `wang test --native`)
- Run from the library root:

```bash
wang test tests/Damage.test.wang
wang test --native tests/Damage.test.wang
```

## License

See `LICENSE`.
