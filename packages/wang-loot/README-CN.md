# wang-loot

[English](README.md) | 简体中文

Wang 确定性权重掉落表：Park-Miller 伪随机、每次掉落数量范围与保底计数。纯 Wang，运行时零依赖。

## 能力
- `NewRng(seed)`、`NextInt(rng)`（MINSTD LCG，原地更新状态）、`NextFloat(rng)`
- `NewTable()`、`AddDrop(table, id, weight, min, max, guaranteeEvery)`（带参数校验）
- `Roll(table, rng)` 返回 `Reward { Id, Count, Guaranteed }`；`RollMany(table, rng, n)`
- `TotalWeight(table)`、`MissesFor(table, id)`
- 保底：`GuaranteeEvery > 0` 的掉落连续未命中达到上限时强制命中（多个同时满足按声明顺序）；命中重置计数，其它计数 +1
- 零权重永不选中；空表或全零权重返回空奖励并累加 `TotalRolls`

## 测试
```bash
wang test tests/Loot.test.wang
wang test --native tests/Loot.test.wang
wang test tests/Resources.test.wang
wang test tests/Fixture.test.wang
```

## 资源
- `src/resources/manifest.json`、`src/resources/default-loot.json`；`src/Resources.wang`：`ManifestJson`、`ValidateManifest`、`ValidateTable`
- 测试夹具：`tests/resources/sample-loot.json`。
