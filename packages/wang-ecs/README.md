# wang-ecs

English | [简体中文](README-CN.md)

Lightweight entity-component-system.

## APIs

- `NewWorld`/`CreateEntity`/`DestroyEntity`
- `AddComponent`/`HasComponent`/`GetComponent`/`RemoveComponent` with `Map<string, string>` data
- `Query` returns alive entity ids containing all required components

## Test

```bash
wang test libraries/wang-ecs/tests/*.test.wang
wang test --native libraries/wang-ecs/tests/*.test.wang
```
