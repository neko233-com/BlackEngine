# wang-timerwheel

English | [简体中文](README-CN.md)

Deterministic hashed timer wheel with tick clock.

## APIs

- `New` with slot count and tick duration
- `Add`/`Cancel`/`Pending` timer management
- `AdvanceTicks`/`AdvanceMs` fire due ids in order

## Test

```bash
wang test libraries/wang-timerwheel/tests/*.test.wang
wang test --native libraries/wang-timerwheel/tests/*.test.wang
```
