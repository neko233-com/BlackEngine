# wang-ecs

English | [简体中文](README-CN.md)

Lightweight entity-component-system.

## APIs

- `NewWorld`/`CreateEntity`/`DestroyEntity`
- `AddComponent`/`HasComponent`/`GetComponent`/`RemoveComponent` with `Map<string, string>` data
- `Query` returns alive entity ids containing all required components

## Test

```bash
wang check packages/wang-ecs --ownership
wang test packages/wang-ecs --strict
wang test packages/wang-ecs --wbc --strict
wang test packages/wang-ecs --native --strict
```

## Verified source scope

Official Wang **1.0.11**, BlackEngine **>=0.5.0**. Original 1 tests each Source/WBC/native actual Linux x64 strict-zero in [run52816818232](https://github.com/neko233-com/BlackEngine/actions/runs/52816818232); separate AssetAudit red is not this scope. [Component source v0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/wang-ecs-v0.1.0) points to the same immutable source as [shared selector](https://github.com/neko233-com/BlackEngine/tree/mono-core-foundations-v0.1.0) `767180a3fd7913971ea2f0331b372b1bc50dcf38`; independent installed aggregate strict46/4 and API marker [run52819066075](https://github.com/neko233-com/BlackEngine/actions/runs/52819066075). Use the shared selector to install multiple members together. No separate tagged runtime rerun, Full or physical platform claim.
