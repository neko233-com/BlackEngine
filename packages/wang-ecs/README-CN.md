# wang-ecs

[English](README.md) | 简体中文

轻量实体组件系统。

## API

- `NewWorld`/`CreateEntity`/`DestroyEntity`
- `AddComponent`/`HasComponent`/`GetComponent`/`RemoveComponent`，组件数据为 `Map<string, string>`
- `Query` 返回包含全部指定组件的存活实体 id

## 测试

```bash
wang check packages/wang-ecs --ownership
wang test packages/wang-ecs --strict
wang test packages/wang-ecs --wbc --strict
wang test packages/wang-ecs --native --strict
```
