# BlackEngine-BattleNumber

Engine-level floating combat text runtime for BlackEngine (pure Wang, deterministic, no wall clock or randomness).

## Features

- Styles: colour, outline, font size, scale, crit scale, rise speed, gravity, duration, merge window, show-plus
- Spawning: `Spawn` numeric popups, `SpawnText` custom text (non-empty, at most 32 characters)
- Merging: same style + unit + layer within window merges value and combo; crit can upgrade scale; custom text never merges
- Animation: explicit Euler motion and gravity; `ScaleAt` pop curve (0.7 -> 1.2 -> 1.0); `AlphaAt` fade in/out
- Lifecycle/stats: `Update(dtMs)` expiry, `SpawnedTotal`, `MergedTotal`, `ExpiredTotal`
- Events: `DrainEvents` returns `spawn:`, `merge:`, `expire:`, `clear:` entries
- Config: strict `LoadConfig` with `LastError`
- Resources: `src/resources/manifest.json`, `src/resources/default-styles.json`; fixture `tests/resources/sample-styles.json`
- Tests: VM + native (5 cases total)

## API

`New`, `MakeStyle`, `AddStyle`, `FindStyle`, `HasStyle`, `FormatValue`,
`Spawn`, `SpawnText`, `Update`, `Find`, `ActiveCount`, `Progress`, `ScaleAt`, `AlphaAt`, `Clear`, `DrainEvents`, `LoadConfig`.

## Verify

```bash
wang test tests/BattleNumber.test.wang
wang test --native tests/BattleNumber.test.wang
wang test tests/Resources.test.wang
wang test --native tests/Resources.test.wang
wang test tests/Fixture.test.wang
wang test --native tests/Fixture.test.wang
```

## Dependencies

- `wjson` (`https://github.com/neko233-com/wang-json`, tag `v0.1.0`)

License: MIT


## Wang 1.0.11 canonical source qualification

Official stock Wang1.0.11 CWANG=0, Mac ARM64: strict 146/4 zero diagnostics and original 5 cases each Source/WBC/native, JSON resources and protected comments/literals unchanged. Official graph-only import planner refusal followed by exact bounded qualified alias migration; v3 WangJson773cb30a offline lock unchanged. Receipt `d33c49f8173d00bf717a3e2332a6c16bba57bde8fa42d1fff5925c739a2be0a9`. Named external installed qualification pending. Combat text style, spawn/merge, deterministic motion, lifetime and pooling model only; no UI renderer or physical display.
