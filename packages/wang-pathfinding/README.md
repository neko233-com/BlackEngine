# wang-pathfinding

English | [简体中文](README-CN.md)

Grid A* pathfinding with Manhattan heuristic and blocked-cell support.

## APIs

- `Grid` construction with blocked cell set
- `FindPath` 4-neighbour A* returning shortest path cost and cells
- Deterministic tie-breaking for simulation

## Test

```bash
wang check . --ownership
wang test --strict tests/Pathfinding.test.wang
wang test --strict --native tests/Pathfinding.test.wang
```

Canonical entry: `src/Lib.wang`. Module alias: `Pathfinding`. Wang 1.0.11 and BlackEngine >=0.5.0 are explicit package requirements.
