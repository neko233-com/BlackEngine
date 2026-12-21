# wang-behaviortree

[English](README.md) | 简体中文

带黑板的行为树运行时。

## API

- 节点：`Sequence`、`Selector`、`Inverter`、`Condition`、`SetValue`、`IncValue`、`Wait`、`Success`、`Failure`
- `Tick` 返回 `success`/`failure`/`running`，running 从上次子节点继续
- `Reset` 清理运行状态

## 测试

```bash
wang test libraries/wang-behaviortree/tests/*.test.wang
wang test --native libraries/wang-behaviortree/tests/*.test.wang
```
