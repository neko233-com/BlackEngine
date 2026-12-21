# wang-loot

English | [简体中文](README-CN.md)

Deterministic weighted loot tables for Wang with seeded Park-Miller RNG, per-drop count ranges and pity/guarantee counters. Pure Wang, no dependencies at runtime.

## Features
- `NewRng(seed)`, `NextInt(rng)` (MINSTD LCG, mutates state), `NextFloat(rng)`
- `NewTable()`, `AddDrop(table, id, weight, min, max, guaranteeEvery)` with validation
- `Roll(table, rng)` -> `Reward { Id, Count, Guaranteed }`; `RollMany(table, rng, n)`
- `TotalWeight(table)`, `MissesFor(table, id)`
- Guarantee: when a drop with `GuaranteeEvery > 0` reaches that many consecutive misses it is forced (first eligible drop wins); a hit resets its counter, other counters increment
- Zero-weight drops are never selected; empty or all-zero tables return an empty reward and increment `TotalRolls`

## Test
```bash
wang test tests/Loot.test.wang
wang test --native tests/Loot.test.wang
wang test tests/Resources.test.wang
wang test tests/Fixture.test.wang
```

## Resources
- `src/resources/manifest.json`, `src/resources/default-loot.json`; `src/Resources.wang`: `ManifestJson`, `ValidateManifest`, `ValidateTable`
- Test fixtures in `tests/resources/sample-loot.json`.
