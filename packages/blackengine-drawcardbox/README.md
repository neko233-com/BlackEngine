# BlackEngine-DrawCardBox

**English** | [中文](README-CN.md)

Engine draw-card box (gacha) runtime for BlackEngine: weighted pools, pity threshold, ten-pull rarity guarantee, featured 50/50 with guarantee, duplicate-to-shards conversion, inventory, history, deterministic per-pool RNG, JSON config loading, and listener callbacks.

Part of the `BlackEngine-*` engine library family. Depends on `wang-json` (`WangJson`) for resource validation.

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
│   ├── Resources.wang    # resource validation (WangJson)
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

Official Wang1.0.11 CWANG=0, BlackEngine >=0.5.0. Exact official v3 lock pins WangJson main commit773cb30 (SHA256 `3155c07b47b5c0640de7a5e69bd1ce36d844145d029ff725d820ff1d7138c5e9`), no legacy alias or lock fallback. Mac ARM64 stock strict158/4 zero diagnostics, original three files and 6 cases each Source/WBC/native (18 actual). External alias-only 110 spans and six actual E_REFACTOR_GRAPH planner refusals followed by bounded local declaration/qualifier edits; original protected strings/comments/resource bytes/assertions preserved. Actual receipt `0b4adb6708bb1968a11d3668dcdf9d24dc6d942ffed43b7e2c32b506e3bb9a6d`. Independent exact branch-installed representative Source marker passed [run52860455656](https://github.com/neko233-com/BlackEngine/actions/runs/52860455656), strict159/5 zero and two-row official v3 lock78f23142, qualification `177ce8296da60b51cdc1240ff19dea3369a91d8b9af27eb0d10e1cbc490319ac`. Stable source [DrawCardBox0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/blackengine-drawcardbox-v0.1.0) selects that same exact qualified commit9abc0265 (no separately repeated tag runtime). Game-internal draw-state model only, no payment, real wagering, device or renderer integration.

Once exact WangJson is acquired, run from this package root:

```bash
wang get .
wang check . --ownership --json
wang test . --strict -j1 --result-json
wang test . --strict -j1 --wbc --result-json
wang test . --strict -j1 --native
```

## License

See `LICENSE`.
