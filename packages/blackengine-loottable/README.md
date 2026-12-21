# BlackEngine-LootTable

**English** | [中文](README-CN.md)

Engine loot/drop table runtime for BlackEngine: weighted entries, seeded RNG, quantity ranges, per-entry pity, guaranteed rolls, JSON config, event results.

Part of the `BlackEngine-*` engine library family. Depends on `wang-json` (`wjson`) for JSON parsing and resource validation.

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
│   ├── Resources.wang    # manifest/config validators (wjson)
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
