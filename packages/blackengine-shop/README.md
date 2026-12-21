# BlackEngine-Shop

**English** | [中文](README-CN.md)

Engine shop runtime for BlackEngine: offers with discounts and stock, multi-currency wallet, per-day purchase limits, purchase records, category listing, events, JSON config.

Part of the `BlackEngine-*` engine library family. Depends on `wang-json` (`wjson`) for JSON parsing and resource validation.

## Features

- Offer fields: `Id`, `ItemId`, `Price`, `DiscountPercent` (0..100), `Stock` (-1 = unlimited), `PerDayLimit` (0 = unlimited), `Category`
- `AddOffer` validates fields and duplicates (`bad_offer`, `duplicate_offer`); `FindOffer`, `HasOffer`, `OffersByCategory`
- `UnitPrice(offer) = Price * (100 - DiscountPercent) / 100`; `SetDiscount`, `SetStock` (`bad_discount`, `bad_stock`, `unknown_offer`)
- Wallet: `AddBalance(currency, amount)`, `BalanceOf(currency)` (`bad_amount`)
- `Buy(offerId, currency, qty)` validates in order: `unknown_offer`, `bad_quantity`, `out_of_stock`, `daily_limit`, `insufficient_funds`; on success deducts balance, decrements finite stock, records daily count and `PurchaseRecord`, emits event, returns `PurchaseResult`
- `SetDay(day)` switches the day and resets per-offer daily counts; `DailyPurchased(offerId)`, `PurchaseCount`, `DrainEvents`
- `LoadConfig` reads `day`, optional `balances[]`, required non-empty `offers[]` (`invalid_json`, `not_object`, `bad_day`, `missing_offers`, `bad_balance`, `bad_offer`, `duplicate_offer`)

## Directory Layout

```
BlackEngine-Shop/
├── wang.toml
├── LICENSE
├── README.md
├── README-CN.md
├── src/
│   ├── Lib.wang          # runtime API (entry)
│   ├── Resources.wang    # manifest/config validators (wjson)
│   └── resources/        # default resources shipped with the library
│       ├── manifest.json
│       └── default-shop.json
└── tests/
    ├── Shop.test.wang
    ├── Resources.test.wang
    ├── Fixture.test.wang
    └── resources/        # test-only fixtures (never shipped as defaults)
        └── sample-shop.json
```

## API Overview

- `New`, `AddOffer`, `FindOffer`, `HasOffer`, `OffersByCategory`, `UnitPrice`
- `SetDiscount`, `SetStock`, `AddBalance`, `BalanceOf`, `SetDay`, `DailyPurchased`
- `Buy`, `PurchaseCount`, `DrainEvents`, `LoadConfig(box, json)`

## Resources and Testing

- Default resources: `src/resources/manifest.json`, `src/resources/default-shop.json`; test fixture `tests/resources/sample-shop.json`
- Tests: `Shop.test.wang` (3), `Resources.test.wang` (1), `Fixture.test.wang` (1)
- All tests pass in both VM and native modes (`wang test` / `wang test --native`)
- Run from the library root:

```bash
wang test tests/Shop.test.wang
wang test --native tests/Shop.test.wang
```

## License

See `LICENSE`.
