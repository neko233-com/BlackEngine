# BlackEngine-Shop

[English](README.md) | **中文**

BlackEngine 商店运行时：带折扣与库存的商品、多币种钱包、每日限购、购买记录、分类查询、事件与 JSON 配置。

属于 `BlackEngine-*` 游戏引擎专属库家族。JSON 解析与资源校验依赖 `wang-json`（`wjson`）。

## 特性

- 商品字段：`Id`、`ItemId`、`Price`、`DiscountPercent`（0..100）、`Stock`（-1 表示无限）、`PerDayLimit`（0 表示不限）、`Category`
- `AddOffer` 校验字段与重复 id（`bad_offer`、`duplicate_offer`）；`FindOffer`、`HasOffer`、`OffersByCategory`
- `UnitPrice(offer) = Price * (100 - DiscountPercent) / 100`；`SetDiscount`、`SetStock`（`bad_discount`、`bad_stock`、`unknown_offer`）
- 钱包：`AddBalance(currency, amount)`、`BalanceOf(currency)`（`bad_amount`）
- `Buy(offerId, currency, qty)` 按顺序校验：`unknown_offer`、`bad_quantity`、`out_of_stock`、`daily_limit`、`insufficient_funds`；成功后扣款、扣有限库存、累计当日次数并写入 `PurchaseRecord`，发出事件并返回 `PurchaseResult`
- `SetDay(day)` 切换日期并重置当日限购计数；`DailyPurchased(offerId)`、`PurchaseCount`、`DrainEvents`
- `LoadConfig` 读取 `day`、可选 `balances[]`、必填非空 `offers[]`（`invalid_json`、`not_object`、`bad_day`、`missing_offers`、`bad_balance`、`bad_offer`、`duplicate_offer`）

## 目录结构

```
BlackEngine-Shop/
├── wang.toml
├── LICENSE
├── README.md
├── README-CN.md
├── src/
│   ├── Lib.wang          # 运行时 API（入口）
│   ├── Resources.wang    # manifest/config 校验（wjson）
│   └── resources/        # 库自带的默认资源
│       ├── manifest.json
│       └── default-shop.json
└── tests/
    ├── Shop.test.wang
    ├── Resources.test.wang
    ├── Fixture.test.wang
    └── resources/        # 仅测试用夹具（不随默认资源发布）
        └── sample-shop.json
```

## API 概览

- `New`、`AddOffer`、`FindOffer`、`HasOffer`、`OffersByCategory`、`UnitPrice`
- `SetDiscount`、`SetStock`、`AddBalance`、`BalanceOf`、`SetDay`、`DailyPurchased`
- `Buy`、`PurchaseCount`、`DrainEvents`、`LoadConfig(box, json)`

## 资源与测试

- 默认资源：`src/resources/manifest.json`、`src/resources/default-shop.json`；测试夹具：`tests/resources/sample-shop.json`
- 测试：`Shop.test.wang`（3）、`Resources.test.wang`（1）、`Fixture.test.wang`（1）
- 全部测试在 VM 与 native 模式均通过（`wang test` / `wang test --native`）
- 在库根目录执行：

```bash
wang test tests/Shop.test.wang
wang test --native tests/Shop.test.wang
```

## 许可证

见 `LICENSE`。
