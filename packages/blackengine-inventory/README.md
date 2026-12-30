# BlackEngine-Inventory

**English** | [中文](README-CN.md)

Engine inventory runtime for BlackEngine: item definitions, stacked slots, weight limits, locked slots, container transfers, crafting recipes with transactional rollback, JSON config.

Part of the `BlackEngine-*` engine library family. Depends on `wang-json` (`WangJson`) for JSON parsing and resource validation.

## Features

- Item definitions with `MaxStack`, `Weight`, `Tag` (`AddItemDef`)
- Fixed-capacity containers with optional `MaxWeight` (0 = unlimited)
- Stack merging and empty-slot fill on `AddItem`; partial add reports `no_space`
- `RemoveItem`, `Count`, `AvailableCount`, `CanAdd`
- Slots can be locked (`SetSlotLocked`): locked stacks are skipped by auto-add, auto-remove and moves
- `MoveItem` across containers with capacity/weight checks
- Recipes with `CanCraft` and transactional `Craft` (rolls back inputs if output cannot fit). Repeated ingredients count toward one combined requirement.
- Event log (`DrainEvents`) and JSON config loader
- Default resources under `src/resources/` and test fixtures under `tests/resources/`

## Directory Layout

```
BlackEngine-Inventory/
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

- `New`, `AddItemDef`, `AddContainer`, `AddRecipe`, `FindItem`, `FindContainer`, `FindRecipe`
- `AddItem`, `RemoveItem`, `Count`, `AvailableCount`, `CanAdd`, `TotalWeight`
- `SetSlotLocked`, `MoveItem(fromId, slotIndex, toId, count)`
- `CanCraft`, `Craft`
- `DrainEvents`, `LoadConfig(store, json)`

## Resources and Testing

- Default resources: `src/resources/manifest.json`, `src/resources/default-inventory.json`; test fixture `tests/resources/sample-inventory.json`
- Tests: Inventory.test.wang (3), Resources.test.wang (1), Fixture.test.wang (1)
- Run from the library root:

```bash
wang test tests/<Suite>.test.wang
wang test --native tests/<Suite>.test.wang
```

## License

See `LICENSE`.

## Wang / BlackEngine compatibility

Requires Wang **1.0.11**, declares BlackEngine **>=0.5.0**; exact v3 lock pins `WangJson` public commit `773cb30ac82968053c8108b3193bffce6f522b84`. Original three test files: actual official Mac ARM64 `CWANG=0` strict ownership zero and Source VM/WBC each **5/5**; exact same source independently Linux x64 native **5/5** in [run52811314612](https://github.com/neko233-com/BlackEngine/actions/runs/52811314612) (artifact summary SHA256 `9276bb9759acaf4ba6a6b61d3259f55c8e20d0ecd3e66c38975a2d589ba802f2`). This is focused mono source qualification, not a full engine/platform claim.

Immutable [component source release v0.1.1](https://github.com/neko233-com/BlackEngine/releases/tag/blackengine-inventory-v0.1.1) equals `1a5183b6b756312e1fe84971e127d75aeb34f6df`; actual independent two-package installed source graph used the same-tree [shared selector mono-inventory-camera-v0.1.1](https://github.com/neko233-com/BlackEngine/tree/mono-inventory-camera-v0.1.1), strict194/6 zero and exact Source marker in [run52813321990](https://github.com/neko233-com/BlackEngine/actions/runs/52813321990), receipt SHA256 `1a55f70d8819016290a9e8256d4db194720b45e4ede37d8d7833edd7de1d4220`. Distinct PascalCase aliases `GameInventory`, `GameCamera2D` avoid compiler-reserved names. No separately repeated install per component tag.
