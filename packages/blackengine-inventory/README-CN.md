# BlackEngine-Inventory

[English](README.md) | **中文**

BlackEngine 背包运行时：物品定义、堆叠槽位、负重上限、锁定槽位、容器转移、带回滚的合成配方与 JSON 配置。

属于 `BlackEngine-*` 游戏引擎专属库家族。JSON 解析与资源校验依赖 `wang-json`（`WangJson`）。

## 特性

- Item definitions with `MaxStack`, `Weight`, `Tag` (`AddItemDef`)
- Fixed-capacity containers with optional `MaxWeight` (0 = unlimited)
- Stack merging and empty-slot fill on `AddItem`; partial add reports `no_space`
- `RemoveItem`, `Count`, `AvailableCount`, `CanAdd`
- Slots can be locked (`SetSlotLocked`): locked stacks are skipped by auto-add, auto-remove and moves
- `MoveItem` across containers with capacity/weight checks
- `CanCraft` 会合计配方中重复出现的材料。产物放不下时，`Craft` 会恢复消耗的材料。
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
│   ├── Resources.wang    # manifest/config 校验（WangJson）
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
- 测试：Inventory.test.wang (3), Resources.test.wang (1), Fixture.test.wang (1)
- 在库根目录运行：

```bash
wang test tests/<Suite>.test.wang
wang test --native tests/<Suite>.test.wang
```

## 许可

见 `LICENSE`。

## Wang / BlackEngine 兼容

要求Wang **1.0.11**，声明BlackEngine **>=0.5.0**；v3锁定 WangJson 公开提交 `773cb30ac82968053c8108b3193bffce6f522b84`。原3测试文件实际官方Mac ARM64 CWANG=0严格所有权零诊断，Source VM/WBC 各 **5/5**；同一源码独立 Linux x64 native **5/5**（[run52811314612](https://github.com/neko233-com/BlackEngine/actions/runs/52811314612)）。仅此单仓源码范围，不声明完整引擎或其他平台。

不可变[组件源码发布v0.1.1](https://github.com/neko233-com/BlackEngine/releases/tag/blackengine-inventory-v0.1.1)等于1a5183b6；实际两模块安装图使用同树共享标签 `mono-inventory-camera-v0.1.1`，严格194/6零诊断及Source集成marker通过（[run52813321990](https://github.com/neko233-com/BlackEngine/actions/runs/52813321990)），消费者别名GameInventory、GameCamera2D。未声称每个组件标签分别重复安装。
