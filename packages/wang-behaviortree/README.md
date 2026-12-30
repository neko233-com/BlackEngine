# wang-behaviortree

English | [简体中文](README-CN.md)

Behavior tree runtime with blackboard.

## APIs

- Nodes: `Sequence`, `Selector`, `Inverter`, `Condition`, `SetValue`, `IncValue`, `Wait`, `Success`, `Failure`
- `Tick` returns `success`/`failure`/`running`; `running` resumes from saved child index
- `Reset` clears running state

## Test

```bash
wang check . --ownership
wang test --strict tests/BehaviorTree.test.wang
wang test --strict --native tests/BehaviorTree.test.wang
```

Canonical entry: `src/Lib.wang`. Module alias: `BehaviorTree`. Wang 1.0.11 and BlackEngine >=0.5.0 are explicit package requirements.
