# BlackEngine-SaveSystem

**English** | [中文](README-CN.md)

Versioned save-slot system for BlackEngine: JSON object slots, deterministic checksum verification, sequential version migrations, autosave rotation, slot capacity limits, JSON config.

Part of the `BlackEngine-*` engine library family. Depends on `wang-json` (`WangJson`) for JSON parsing and resource validation.

## Features

- JSON object slots with `WriteSlot`, `ReadSlot`, `DeleteSlot`, `HasSlot`
- Deterministic checksum detects tampered or corrupted payloads (`corrupt`)
- Sequential migrations via `Migrator` interface and `AddMigration`
- Autosave ring rotation (`SaveAuto`, `AutoSlots`, stable `auto:N` IDs)
- Monotonic sequence numbers and slot metadata (`SlotInfoAt`)
- Slot capacity limit (`MaxSlots`) and structured `LastError` codes
- JSON config loader and default resources under `src/resources/`

## Directory Layout

```
BlackEngine-SaveSystem/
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

- `New(currentVersion, maxSlots, autoSlots)`, `Checksum(text)`
- `WriteSlot`, `ReadSlot`, `DeleteSlot`, `HasSlot`, `SlotCount`, `SlotInfoAt`, `FindSlot`
- `AddMigration(store, fromVersion, toVersion, handler)`, `MigrateSlot(store, id)`
- `SaveAuto(store, payload) -> slotId`
- `LoadConfig(store, json)`

## Resources and Testing

- Default resources: `src/resources/manifest.json`, `src/resources/default-save.json`; test fixture `tests/resources/sample-save.json`
- Tests: Save.test.wang (3), Resources.test.wang (1), Fixture.test.wang (1)
- Run from the library root:

```bash
wang test tests/<Suite>.test.wang
wang test --native tests/<Suite>.test.wang
```

## License

See `LICENSE`.

## Wang / BlackEngine compatibility

Requires Wang **1.0.11**, declares BlackEngine **>=0.5.0**, exact v3 lock pins `WangJson` public commit `773cb30ac82968053c8108b3193bffce6f522b84`. Official Mac ARM64 stock CWANG=0 strict ownership zero (139/4 functions/modules), original three test files each Source VM/WBC/native **5/5**, exact raw receipt `d9fe62f72815dd7999f3268a74206407385e817c60d25e61538cd9788e69f442`. Scope exact mono package source only, independent installed source selector pending; no full engine/platform or physical claim.
