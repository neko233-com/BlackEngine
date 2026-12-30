# wang-replay

English | [简体中文](README-CN.md)

Deterministic input-frame replay log.

## APIs

- `New`/`Record` frame tick, input mask and axis values
- `Serialize`/`Parse` stable `R1|seed|...` text format
- `Checksum`/`Verify` SHA-256 integrity, `Truncate`/`InputAt` helpers

## Test

```bash
wang check packages/wang-replay --ownership
wang test packages/wang-replay --strict
wang test packages/wang-replay --wbc --strict
wang test packages/wang-replay --native --strict
```
