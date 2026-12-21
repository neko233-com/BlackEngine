# BlackEngine-LootTable

[English](README.md) | **中文**

BlackEngine 掉落表运行时：权重条目、可复现随机数、数量区间、逐条目保底、保底次数、JSON 配置与掉落结果。

属于 `BlackEngine-*` 游戏引擎专属库家族。JSON 解析与资源校验依赖 `wang-json`（`wjson`）。

## 特性

- Deterministic Park-Miller RNG (`NewRng`, `NextInt`), same seed gives identical rolls
- Weighted entries with quantity range (`MinCount`..`MaxCount`)
- Per-entry pity threshold with bonus `PityCount` and automatic counter reset
- Guaranteed minimum rolls and table roll counters (`ResetTable`)
- Enable/disable entries at runtime and query `TotalWeight`
- JSON config loader (`LoadConfig`) with explicit `LastError` codes
- Default resources under `src/resources/` and isolated fixtures under `tests/resources/`
- Bilingual README switch (English / 中文)

## 目录结构

```
BlackEngine-LootTable/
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

- `New`, `NewRng`, `NextInt`
- `AddTable(box, id, name, guaranteedRolls)`, `AddEntry(box, tableId, entryId, itemId, weight, minCount, maxCount, pityThreshold, pityCount, tag)`
- `SetEntryEnabled`, `TotalWeight`, `ResetTable`, `FindTable`
- `Roll(box, tableId, rolls, rng) -> List<DropResult>`, `TotalCount(results, itemId)`
- `LoadConfig(box, json)`

## 资源与测试

- 默认资源：`src/resources/manifest.json`, `src/resources/default-loot.json`; test fixture `tests/resources/sample-loot.json`
- 测试：LootTable.test.wang (2), Resources.test.wang (1), Fixture.test.wang (1)
- 在库根目录运行：

```bash
wang test tests/<Suite>.test.wang
wang test --native tests/<Suite>.test.wang
```

## 许可

见 `LICENSE`。
