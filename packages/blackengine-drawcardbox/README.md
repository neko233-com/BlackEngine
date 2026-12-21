# BlackEngine-DrawCardBox

**English** | [中文](README-CN.md)

Engine draw-card box (gacha) runtime for BlackEngine: weighted pools, pity threshold, ten-pull rarity guarantee, featured 50/50 with guarantee, duplicate-to-shards conversion, inventory, history, deterministic per-pool RNG, JSON config loading, and listener callbacks.

Part of the `BlackEngine-*` engine library family. Depends on `wang-json` (`wjson`) for resource validation.

## Features

- Cards with `Rarity`, `Weight`, `Tags`; pools with weighted entries
- Pity threshold (`pityThreshold`, `guaranteeRarity`) and ten-pull guarantee (`tenGuaranteeRarity`)
- Featured card 50/50 with `FeaturedGuaranteed` carry-over (`SetFeatured(pool, card, chance)`)
- Deterministic Park–Miller RNG per pool: `SeedPool(box, poolId, seed)`
- Duplicates convert to `duplicateShards`; new cards added to inventory
- Currency deduction (`singleCost` / `tenCost`), `insufficient_currency` / `bad_count` / `empty_pool` errors
- JSON config (`LoadConfig`) with `featuredRate` as integer permille (0–1000)
- `Listener`: `OnCardDrawn`, `OnNewCard`, `OnDuplicate`, `OnPity`, `OnInsufficientCurrency`, `OnDrawFinished`
- Full history via `HistoryLen`, `HistoryAt`

## Directory Layout

```
BlackEngine-DrawCardBox/
├── wang.toml
├── src/
│   ├── Lib.wang          # runtime API (entry)
│   ├── Resources.wang    # resource validation (wjson)
│   └── resources/        # default resources shipped with the library
│       ├── manifest.json
└── tests/
    ├── DrawCard.test.wang
    ├── Resources.test.wang
    ├── Fixture.test.wang
    └── resources/        # test-only fixtures (load from here in tests)
```

## API Overview

- `New`, `AddCard`, `FindCard`, `HasCard`, `AddPool`, `FindPool`, `HasPool`, `AddPoolEntry`, `RemovePoolEntry`
- `SetFeatured`, `SetPity`, `SeedPool`, `ResetPool`, `GetSinceGuarantee`, `IsFeaturedGuaranteed`
- `AddCurrency`, `GetCurrency`, `Draw(box, poolId, count) -> List<DrawResult>`
- `CountOf`, `OwnedCount`, `HistoryLen`, `HistoryAt`, `LoadConfig`

See `src/Lib.wang` for full signatures and class fields.

## Resources

`src/resources/manifest.json` and `src/resources/default-bag.json`. Test fixtures are isolated in `tests/resources/sample-bag.json`.

## Build and Test

```bash
# run VM tests
wang test tests/DrawCard.test.wang
wang test tests/Resources.test.wang
wang test tests/Fixture.test.wang

# run native tests
wang test --native tests/DrawCard.test.wang
wang test --native tests/Resources.test.wang
wang test --native tests/Fixture.test.wang
```

Requires the Wang CLI (`wang`) and dependency fetching for `https://github.com/neko233-com/wang-json` (tag `v0.1.0`).

## License

See `LICENSE`.
