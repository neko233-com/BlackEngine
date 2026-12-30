# wang-behaviortree

[English](README.md) | 简体中文

带黑板的行为树运行时。

## API

- 节点：`Sequence`、`Selector`、`Inverter`、`Condition`、`SetValue`、`IncValue`、`Wait`、`Success`、`Failure`
- `Tick` 返回 `success`/`failure`/`running`，running 从上次子节点继续
- `Reset` 清理运行状态

## 测试

```bash
wang check . --ownership
wang test --strict tests/BehaviorTree.test.wang
wang test --strict --native tests/BehaviorTree.test.wang
```

Canonical entry: `src/Lib.wang`. Module alias: `BehaviorTree`. Wang 1.0.11 and BlackEngine >=0.5.0 are explicit package requirements.
