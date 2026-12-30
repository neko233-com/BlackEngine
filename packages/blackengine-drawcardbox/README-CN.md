# BlackEngine-DrawCardBox

[English](README.md) | **中文**

BlackEngine 抽卡盒子（gacha）运行时：加权卡池、保底计数、十连稀有度保底、UP 角色 50/50 歪了下次必中、重复转碎片、背包、历史记录、每池确定性随机数、JSON 配置加载与监听器回调。

属于 `BlackEngine-*` 游戏引擎专属库家族。资源校验依赖 `wang-json`（`WangJson`）。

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
│   ├── Resources.wang    # 资源校验（WangJson）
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

官方 Wang1.0.11 CWANG=0，BlackEngine >=0.5.0。官方 v3 锁固定 WangJson main 提交773cb30（SHA256 `3155c07b47b5c0640de7a5e69bd1ce36d844145d029ff725d820ff1d7138c5e9`），不要更新锁或兼容旧别名。Mac ARM64 stock 严格158/4 零诊断；原三个文件、6用例各 Source/WBC/native（18次实际执行），110个外部限定别名区间与6次 E_REFACTOR_GRAPH 后限定的本地导入替换；原字面量/注释/资源/断言保持不变。实际凭证 `0b4adb6708bb1968a11d3668dcdf9d24dc6d942ffed43b7e2c32b506e3bb9a6d`。独立分支命名安装实际通过 [run52860455656](https://github.com/neko233-com/BlackEngine/actions/runs/52860455656)，strict159/5 零诊断与代表 Source marker，2行 v3 锁78f23142，凭证 `177ce8296da60b51cdc1240ff19dea3369a91d8b9af27eb0d10e1cbc490319ac`；稳定源码 [DrawCardBox0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/blackengine-drawcardbox-v0.1.0) 指向同一个已验提交9abc0265，未重复执行 tag 安装。本包仅游戏内抽卡状态模型，不涉及支付、真实下注、设备或渲染。

安装准确 WangJson 后，在本包根目录执行：

```bash
wang get .
wang check . --ownership --json
wang test . --strict -j1 --result-json
wang test . --strict -j1 --wbc --result-json
wang test . --strict -j1 --native
```

## 许可证

见 `LICENSE`。
