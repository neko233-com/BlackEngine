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
