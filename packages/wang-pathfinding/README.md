# wang-pathfinding

English | [简体中文](README-CN.md)

Grid A* pathfinding with Manhattan heuristic and blocked-cell support.

## APIs

- `Grid` construction with blocked cell set
- `FindPath` 4-neighbour A* returning shortest path cost and cells
- Deterministic tie-breaking for simulation

## Test

```bash
wang test libraries/wang-pathfinding/tests/*.test.wang
wang test --native libraries/wang-pathfinding/tests/*.test.wang
```
