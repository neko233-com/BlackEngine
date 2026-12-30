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
wang test --strict --wbc tests/BehaviorTree.test.wang
wang test --strict --native tests/BehaviorTree.test.wang
```

Canonical entry: `src/Lib.wang`. Module alias: `BehaviorTree`. Wang 1.0.11 and BlackEngine >=0.5.0 are explicit package requirements.

当前独立合成验收：官方 Wang 1.0.11 Linux x64（限定 experimental），CWANG=0。源码提交 `0531708d406f8cc05a6fc1bc2098371fce5cb783`，tree `9e21ca9f80217bde3049508612bdfe7d70b61231`；[run 52766028379](https://github.com/neko233-com/BlackEngine/actions/runs/52766028379)，证据归档 16,979 字节，SHA256 `7506539fc63070ff3af65e47f9c1f32e9d9ccf2b0efd36549cb1b4a0df104d36`。 严格所有权 0 诊断，Source/WBC/native 各 2/2，无失败/不支持；不代表整个引擎联测或其他平台。
