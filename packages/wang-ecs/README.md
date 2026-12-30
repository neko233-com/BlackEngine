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
