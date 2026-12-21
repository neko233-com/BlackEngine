# wang-replay

English | [简体中文](README-CN.md)

Deterministic input-frame replay log.

## APIs

- `New`/`Record` frame tick, input mask and axis values
- `Serialize`/`Parse` stable `R1|seed|...` text format
- `Checksum`/`Verify` SHA-256 integrity, `Truncate`/`InputAt` helpers

## Test

```bash
wang test libraries/wang-replay/tests/*.test.wang
wang test --native libraries/wang-replay/tests/*.test.wang
```
