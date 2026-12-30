# wang-timerwheel

English | [简体中文](README-CN.md)

Deterministic hashed timer wheel with tick clock.

## APIs

- `New` with slot count and tick duration
- `Add`/`Cancel`/`Pending` timer management
- `AdvanceTicks`/`AdvanceMs` fire due ids in order

## Test

```bash
wang check packages/wang-timerwheel --ownership
wang test packages/wang-timerwheel --strict
wang test packages/wang-timerwheel --wbc --strict
wang test packages/wang-timerwheel --native --strict
```

## Wang / BlackEngine source qualification

Wang **1.0.11**, BlackEngine **>=0.5.0**, independent own version 0.1.0. Exact official Linux x64 CWANG=0 source qualification [run52821686902](https://github.com/neko233-com/BlackEngine/actions/runs/52821686902) original component 2/2 each Source/WBC/native. Independent installed [shared mono-fixed-noise-wheel-v0.1.0](https://github.com/neko233-com/BlackEngine/tree/mono-fixed-noise-wheel-v0.1.0) source exact `70ba1a217f455ce5edfb4b61289d211388c07619` passed official Linux x64 strict43/4 zero and representative combined Source marker ([run52823311827](https://github.com/neko233-com/BlackEngine/actions/runs/52823311827), exact v3 lock67ba7453, raw receipt `e6def116cef800464b645bbc6a8602b33a98a751a0ae8bd79ed713e10c166fe7`). [Component release wang-timerwheel-v0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/wang-timerwheel-v0.1.0), same source; no independent per-component reinstall, full engine, physical or other-target claim.
