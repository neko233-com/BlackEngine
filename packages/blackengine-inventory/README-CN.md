# BlackEngine-Inventory

[English](README.md) | **中文**

BlackEngine 背包运行时：物品定义、堆叠槽位、负重上限、锁定槽位、容器转移、带回滚的合成配方与 JSON 配置。

属于 `BlackEngine-*` 游戏引擎专属库家族。JSON 解析与资源校验依赖 `wang-json`（`wjson`）。

## 特性

- Item definitions with `MaxStack`, `Weight`, `Tag` (`AddItemDef`)
- Fixed-capacity containers with optional `MaxWeight` (0 = unlimited)
- Stack merging and empty-slot fill on `AddItem`; partial add reports `no_space`
- `RemoveItem`, `Count`, `AvailableCount`, `CanAdd`
- Slots can be locked (`SetSlotLocked`): locked stacks are skipped by auto-add, auto-remove and moves
- `MoveItem` across containers with capacity/weight checks
- Recipes with `CanCraft` and transactional `Craft` (rolls back inputs if output cannot fit)
- Event log (`DrainEvents`) and JSON config loader
- Default resources under `src/resources/` and test fixtures under `tests/resources/`

## 目录结构

```
BlackEngine-Inventory/
├── wang.toml
├── LICENSE
├── README.md
├── README-CN.md
├── src/
│   ├── Lib.wang          # 运行时 API（入口）
│   ├── Resources.wang    # manifest/config 校验（wjson）
│   └── resources/        # 库自带的默认资源
│       ├── manifest.json
│       └── default-*.json / default-*.md
└── tests/
    ├── <Suite>.test.wang
    ├── Resources.test.wang
    ├── Fixture.test.wang
    └── resources/        # 仅测试用夹具（不随默认资源发布）
```

## API 概览

- `New`, `AddItemDef`, `AddContainer`, `AddRecipe`, `FindItem`, `FindContainer`, `FindRecipe`
- `AddItem`, `RemoveItem`, `Count`, `AvailableCount`, `CanAdd`, `TotalWeight`
- `SetSlotLocked`, `MoveItem(fromId, slotIndex, toId, count)`
- `CanCraft`, `Craft`
- `DrainEvents`, `LoadConfig(store, json)`

## 资源与测试

- 默认资源：`src/resources/manifest.json`, `src/resources/default-inventory.json`; test fixture `tests/resources/sample-inventory.json`
- 测试：Inventory.test.wang (2), Resources.test.wang (1), Fixture.test.wang (1)
- 在库根目录运行：

```bash
wang test tests/<Suite>.test.wang
wang test --native tests/<Suite>.test.wang
```

## 许可

见 `LICENSE`。
