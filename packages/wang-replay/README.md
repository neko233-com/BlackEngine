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

## Verified source scope

Official Wang **1.0.11**, BlackEngine **>=0.5.0**. Original 1 tests each Source/WBC/native actual Linux x64 strict-zero in [run52816818232](https://github.com/neko233-com/BlackEngine/actions/runs/52816818232); separate AssetAudit red is not this scope. [Component source v0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/wang-replay-v0.1.0) points to the same immutable source as [shared selector](https://github.com/neko233-com/BlackEngine/tree/mono-core-foundations-v0.1.0) `767180a3fd7913971ea2f0331b372b1bc50dcf38`; independent installed aggregate strict46/4 and API marker [run52819066075](https://github.com/neko233-com/BlackEngine/actions/runs/52819066075). Use the shared selector to install multiple members together. No separate tagged runtime rerun, Full or physical platform claim.
