# BlackEngine-Damage

**English** | [中文](README-CN.md)

Engine damage calculation for BlackEngine: physical, magical and true damage; crit scaling; defense and resistance mitigation; percentage and flat block; configurable rules and JSON config.

Part of the `BlackEngine-*` engine library family. Depends on `wang-json` (`WangJson`) for JSON parsing and resource validation.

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
│   ├── Resources.wang    # manifest/config validators (WangJson)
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

## Wang / BlackEngine compatibility

Requires Wang **1.0.11**, declares BlackEngine **>=0.5.0**; exact v3 lock pins `WangJson` public commit `773cb30ac82968053c8108b3193bffce6f522b84`. Original three test files: actual Mac ARM64 stock `CWANG=0` strict ownership zero and Source VM/WBC each **5/5**; identical source independently Linux x64 native **5/5** in [run52809193871](https://github.com/neko233-com/BlackEngine/actions/runs/52809193871), native receipt SHA256 `2aecaf474e644096ca93ae1f7d21868008955518422e01ea64e65db08c821ca3`. Immutable component [source release v0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/blackengine-damage-v0.1.0) equals `ec9158924acc19eacbaf547132a8c50c7dd5fc90`; actual six-subdir installed source consumer used the same-tree [shared selector mono-gameplay-v0.1.0](https://github.com/neko233-com/BlackEngine/tree/mono-gameplay-v0.1.0), strict266/10 zero and actual aggregate Source marker in [run52812762406](https://github.com/neko233-com/BlackEngine/actions/runs/52812762406), receipt `d7bd58b334adc27785c89320371f6b5406e807902d6779d7c365fe3ec456c37f`. Use a distinct PascalCase consumer alias (e.g. `GameTimer`, not reserved `Timer`). This is focused mono package source and shared-selector aggregate proof, not a separately repeated install under each component tag or full engine/platform qualification.
