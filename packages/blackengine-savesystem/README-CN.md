# BlackEngine-SaveSystem

[English](README.md) | **中文**

BlackEngine 存档系统：JSON 对象槽位、确定性校验和、顺序版本迁移、自动存档轮换、槽位上限与 JSON 配置。

属于 `BlackEngine-*` 游戏引擎专属库家族。JSON 解析与资源校验依赖 `wang-json`（`WangJson`）。

## 特性

- JSON object slots with `WriteSlot`, `ReadSlot`, `DeleteSlot`, `HasSlot`
- Deterministic checksum detects tampered or corrupted payloads (`corrupt`)
- 事务化顺序迁移：通过 `Migrator` / `AddMigration` 暂存完整合法迁移链后一次提交槽位，缺失、失败或越过目标版本的步骤保留原始内容、版本、校验和及序号。可信用户回调在槽位之外的副作用不在回滚范围内。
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

- `New(currentVersion, maxSlots, autoSlots)`, `Checksum(text)`
- `WriteSlot`, `ReadSlot`, `DeleteSlot`, `HasSlot`, `SlotCount`, `SlotInfoAt`, `FindSlot`
- `AddMigration(store, fromVersion, toVersion, handler)`, `MigrateSlot(store, id)`
- `SaveAuto(store, payload) -> slotId`
- `LoadConfig(store, json)`

## 资源与测试

- 默认资源：`src/resources/manifest.json`, `src/resources/default-save.json`; test fixture `tests/resources/sample-save.json`
- 测试：Save.test.wang (4), Resources.test.wang (1), Fixture.test.wang (1)
- 在库根目录运行：

```bash
wang test tests/<Suite>.test.wang
wang test --native tests/<Suite>.test.wang
```

## 许可

见 `LICENSE`。

## Wang / BlackEngine 兼容

要求Wang **1.0.11**，声明BlackEngine **>=0.5.0**；v3锁定WangJson公开提交 `773cb30ac82968053c8108b3193bffce6f522b84`。实际官方Mac ARM64 CWANG=0严格零（139/4函数/模块），原3测试文件Source VM/WBC/native各 **5/5**。仅此单仓源码范围，独立安装已验证：[共享源码标签 mono-save-scene-v0.1.0](https://github.com/neko233-com/BlackEngine/tree/mono-save-scene-v0.1.0) 精确82d85f88e62c44dadf2cd120d7e67ab40169a1e9，官方 Linux x64 CWANG=0 严格166/6零诊断，SaveSystem/SceneFlow联合Source代表性用例及v3锁/七项原始记录验证通过（[运行52819073782](https://github.com/neko233-com/BlackEngine/actions/runs/52819073782)）；[独立组件发布](https://github.com/neko233-com/BlackEngine/releases/tag/blackengine-savesystem-v0.1.0)，不声称完整引擎或其他平台。

主分支维护（2027-01-01）：精确官方 Wang 1.0.11 Mac ARM64、CWANG=0，严格所有权检查通过（139 函数、4 模块、29 结构体）。Save.test.wang 4/4 和 Fixture.test.wang 1/1 在 Source VM、WBC、Native 各通过（合计 15/15），包括新增的后段缺失或失败、越过目标版本的回滚以及成功暂存续接。Resources 不受影响，未重跑。现有不可变发布证据和校验和格式不变，本次未创建新组件标签，未验证安装消费或其他平台。
