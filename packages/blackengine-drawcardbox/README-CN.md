# BlackEngine-DrawCardBox

[English](README.md) | **中文**

BlackEngine 抽卡盒子（gacha）运行时：加权卡池、保底计数、十连稀有度保底、UP 角色 50/50 歪了下次必中、重复转碎片、背包、历史记录、每池确定性随机数、JSON 配置加载与监听器回调。

属于 `BlackEngine-*` 游戏引擎专属库家族。资源校验依赖 `wang-json`（`wjson`）。

## 特性

- 卡牌含 `Rarity`、`Weight`、`Tags`；卡池采用加权条目
- 单抽保底（`pityThreshold`、`guaranteeRarity`）与十连保底（`tenGuaranteeRarity`）
- UP 角色 50/50 与歪了下次必中（`SetFeatured(pool, card, chance)`）
- 每池确定性 Park–Miller 随机数：`SeedPool(box, poolId, seed)`
- 重复卡自动转 `duplicateShards`，新卡计入背包
- 货币扣费（`singleCost` / `tenCost`），错误码 `insufficient_currency` / `bad_count` / `empty_pool`
- JSON 配置 `LoadConfig`，`featuredRate` 使用整数千分比（0–1000）
- `Listener`：`OnCardDrawn`、`OnNewCard`、`OnDuplicate`、`OnPity`、`OnInsufficientCurrency`、`OnDrawFinished`
- 历史记录 `HistoryLen`、`HistoryAt`

## 目录结构

```
BlackEngine-DrawCardBox/
├── wang.toml
├── src/
│   ├── Lib.wang          # 运行时 API（入口）
│   ├── Resources.wang    # 资源校验（wjson）
│   └── resources/        # 库默认资源
│       ├── manifest.json
└── tests/
    ├── DrawCard.test.wang
    ├── Resources.test.wang
    ├── Fixture.test.wang
    └── resources/        # 仅测试使用的夹具资源
```

## API 概览

- `New`、`AddCard`、`FindCard`、`HasCard`、`AddPool`、`FindPool`、`HasPool`、`AddPoolEntry`、`RemovePoolEntry`
- `SetFeatured`、`SetPity`、`SeedPool`、`ResetPool`、`GetSinceGuarantee`、`IsFeaturedGuaranteed`
- `AddCurrency`、`GetCurrency`、`Draw(box, poolId, count) -> List<DrawResult>`
- `CountOf`、`OwnedCount`、`HistoryLen`、`HistoryAt`、`LoadConfig`

完整签名与类字段见 `src/Lib.wang`。

## 资源说明

`src/resources/manifest.json` 与 `src/resources/default-bag.json`。测试夹具独立放在 `tests/resources/sample-bag.json`。

## 构建与测试

```bash
# VM 测试
wang test tests/DrawCard.test.wang
wang test tests/Resources.test.wang
wang test tests/Fixture.test.wang

# native 测试
wang test --native tests/DrawCard.test.wang
wang test --native tests/Resources.test.wang
wang test --native tests/Fixture.test.wang
```

需要 Wang CLI（`wang`），并会拉取 `https://github.com/neko233-com/wang-json` 依赖（tag `v0.1.0`）。

## 许可证

见 `LICENSE`。
