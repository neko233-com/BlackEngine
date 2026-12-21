# wang-behaviortree

English | [简体中文](README-CN.md)

Behavior tree runtime with blackboard.

## APIs

- Nodes: `Sequence`, `Selector`, `Inverter`, `Condition`, `SetValue`, `IncValue`, `Wait`, `Success`, `Failure`
- `Tick` returns `success`/`failure`/`running`; `running` resumes from saved child index
- `Reset` clears running state

## Test

```bash
wang test libraries/wang-behaviortree/tests/*.test.wang
wang test --native libraries/wang-behaviortree/tests/*.test.wang
```
