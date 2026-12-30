# wang-pathfinding

[English](README.md) | 简体中文

网格 A* 寻路，支持曼哈顿启发与阻挡格。

## API

- `Grid` 构建与阻挡格设置
- `FindPath` 四邻域 A*，返回最短路径与代价
- 确定性 Tie-break，适合模拟

## 测试

```bash
wang check . --ownership
wang test --strict tests/Pathfinding.test.wang
wang test --strict --native tests/Pathfinding.test.wang
```

Canonical entry: `src/Lib.wang`. Module alias: `Pathfinding`. Wang 1.0.11 and BlackEngine >=0.5.0 are explicit package requirements.
