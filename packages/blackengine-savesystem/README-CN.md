# BlackEngine-SaveSystem

[English](README.md) | **中文**

BlackEngine 存档系统：JSON 对象槽位、确定性校验和、顺序版本迁移、自动存档轮换、槽位上限与 JSON 配置。

属于 `BlackEngine-*` 游戏引擎专属库家族。JSON 解析与资源校验依赖 `wang-json`（`wjson`）。

## 特性

- JSON object slots with `WriteSlot`, `ReadSlot`, `DeleteSlot`, `HasSlot`
- Deterministic checksum detects tampered or corrupted payloads (`corrupt`)
- Sequential migrations via `Migrator` interface and `AddMigration`
- Autosave ring rotation (`SaveAuto`, `AutoSlots`, stable `auto:N` IDs)
- Monotonic sequence numbers and slot metadata (`SlotInfoAt`)
- Slot capacity limit (`MaxSlots`) and structured `LastError` codes
- JSON config loader and default resources under `src/resources/`

## 目录结构

```
BlackEngine-SaveSystem/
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

- `New(currentVersion, maxSlots, autoSlots)`, `Checksum(text)`
- `WriteSlot`, `ReadSlot`, `DeleteSlot`, `HasSlot`, `SlotCount`, `SlotInfoAt`, `FindSlot`
- `AddMigration(store, fromVersion, toVersion, handler)`, `MigrateSlot(store, id)`
- `SaveAuto(store, payload) -> slotId`
- `LoadConfig(store, json)`

## 资源与测试

- 默认资源：`src/resources/manifest.json`, `src/resources/default-save.json`; test fixture `tests/resources/sample-save.json`
- 测试：Save.test.wang (3), Resources.test.wang (1), Fixture.test.wang (1)
- 在库根目录运行：

```bash
wang test tests/<Suite>.test.wang
wang test --native tests/<Suite>.test.wang
```

## 许可

见 `LICENSE`。
