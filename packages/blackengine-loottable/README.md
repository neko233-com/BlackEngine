# BlackEngine-LootTable

**English** | [中文](README-CN.md)

Engine loot/drop table runtime for BlackEngine: weighted entries, seeded RNG, quantity ranges, per-entry pity, guaranteed rolls, JSON config, event results.

Part of the `BlackEngine-*` engine library family. Depends on `wang-json` (`WangJson`) for JSON parsing and resource validation.

## Features

- Deterministic Park-Miller RNG (`NewRng`, `NextInt`), same seed gives identical rolls
- Weighted entries with quantity range (`MinCount`..`MaxCount`)
- Per-entry pity threshold with bonus `PityCount` and automatic counter reset
- Guaranteed minimum rolls and table roll counters (`ResetTable`)
- Enable/disable entries at runtime and query `TotalWeight`
- JSON config loader (`LoadConfig`) with explicit `LastError` codes
- Default resources under `src/resources/` and isolated fixtures under `tests/resources/`
- Bilingual README switch (English / 中文)

## Directory Layout

```
BlackEngine-LootTable/
├── wang.toml
├── LICENSE
├── README.md
├── README-CN.md
├── src/
│   ├── Lib.wang          # runtime API (entry)
│   ├── Resources.wang    # manifest/config validators (WangJson)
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

- `New`, `NewRng`, `NextInt`
- `AddTable(box, id, name, guaranteedRolls)`, `AddEntry(box, tableId, entryId, itemId, weight, minCount, maxCount, pityThreshold, pityCount, tag)`
- `SetEntryEnabled`, `TotalWeight`, `ResetTable`, `FindTable`
- `Roll(box, tableId, rolls, rng) -> List<DropResult>`, `TotalCount(results, itemId)`
- `LoadConfig(box, json)`

## Resources and Testing

- Default resources: `src/resources/manifest.json`, `src/resources/default-loot.json`; test fixture `tests/resources/sample-loot.json`
- Tests: LootTable.test.wang (2), Resources.test.wang (1), Fixture.test.wang (1)
- Run from the library root:

```bash
wang test tests/<Suite>.test.wang
wang test --native tests/<Suite>.test.wang
```

## License

See `LICENSE`.

## Wang / BlackEngine compatibility

Requires Wang **1.0.11**, declares BlackEngine **>=0.5.0**; exact v3 lock pins `WangJson` public commit `773cb30ac82968053c8108b3193bffce6f522b84`. Original three test files: actual Mac ARM64 stock `CWANG=0` strict ownership zero and Source VM/WBC each **4/4**; identical source independently Linux x64 native **4/4** in [run52809193871](https://github.com/neko233-com/BlackEngine/actions/runs/52809193871), native receipt SHA256 `2aecaf474e644096ca93ae1f7d21868008955518422e01ea64e65db08c821ca3`. Immutable component [source release v0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/blackengine-loottable-v0.1.0) equals `ec9158924acc19eacbaf547132a8c50c7dd5fc90`; actual six-subdir installed source consumer used the same-tree [shared selector mono-gameplay-v0.1.0](https://github.com/neko233-com/BlackEngine/tree/mono-gameplay-v0.1.0), strict266/10 zero and actual aggregate Source marker in [run52812762406](https://github.com/neko233-com/BlackEngine/actions/runs/52812762406), receipt `d7bd58b334adc27785c89320371f6b5406e807902d6779d7c365fe3ec456c37f`. Use a distinct PascalCase consumer alias (e.g. `GameTimer`, not reserved `Timer`). This is focused mono package source and shared-selector aggregate proof, not a separately repeated install under each component tag or full engine/platform qualification.
