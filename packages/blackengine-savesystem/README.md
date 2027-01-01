# BlackEngine-SaveSystem

**English** | [中文](README-CN.md)

Versioned save-slot system for BlackEngine: JSON object slots, deterministic checksum verification, sequential version migrations, autosave rotation, slot capacity limits, JSON config.

Part of the `BlackEngine-*` engine library family. Depends on `wang-json` (`WangJson`) for JSON parsing and resource validation.

## Features

- JSON object slots with `WriteSlot`, `ReadSlot`, `DeleteSlot`, `HasSlot`
- Deterministic checksum detects tampered or corrupted payloads (`corrupt`)
- Transactional sequential migrations via `Migrator` and `AddMigration`: the complete valid chain is staged before the slot is committed. A missing/invalid/overshooting step leaves the original payload, version, checksum and sequence intact. This does not roll back side effects of trusted user handlers outside the slot.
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
- Tests: Save.test.wang (4), Resources.test.wang (1), Fixture.test.wang (1)
- Run from the library root:

```bash
wang test tests/<Suite>.test.wang
wang test --native tests/<Suite>.test.wang
```

## License

See `LICENSE`.

## Wang / BlackEngine compatibility

Requires Wang **1.0.11**, declares BlackEngine **>=0.5.0**, exact v3 lock pins `WangJson` public commit `773cb30ac82968053c8108b3193bffce6f522b84`. Official Mac ARM64 stock CWANG=0 strict ownership zero (139/4 functions/modules), original three test files each Source VM/WBC/native **5/5**, exact raw receipt `d9fe62f72815dd7999f3268a74206407385e817c60d25e61538cd9788e69f442`. Scope exact mono package source only. Independently installed source from [shared mono-save-scene-v0.1.0](https://github.com/neko233-com/BlackEngine/tree/mono-save-scene-v0.1.0) at 82d85f88e62c44dadf2cd120d7e67ab40169a1e9: official Linux x64 CWANG=0 strict 166/6 zero, representative combined SaveSystem/SceneFlow Source marker, v3 lock exact and all seven raw records verified (run [52819073782](https://github.com/neko233-com/BlackEngine/actions/runs/52819073782), receipt `5cafeb4cdaa53bc5f334251eea5026586bcc51bf59ebe5620f89dac442e6e7d0`). [Component release blackengine-savesystem-v0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/blackengine-savesystem-v0.1.0), same source; no full engine/platform or physical claim.

Main maintenance (2027-01-01): exact official Wang 1.0.11 Mac ARM64, CWANG=0, strict ownership passed (139 functions, 4 modules, 29 structs). Save.test.wang 4/4 and Fixture.test.wang 1/1 passed in each Source VM, WBC and Native mode (15/15), including new late missing/invalid/overshooting rollback and staged successful continuation. Resources was unaffected and not rerun. Existing immutable release evidence and checksum format remain unchanged; no new component tag, installed-consumer or other-platform claim.
