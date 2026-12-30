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
wang test --strict --wbc tests/Pathfinding.test.wang
wang test --strict --native tests/Pathfinding.test.wang
```

Canonical entry: `src/Lib.wang`. Module alias: `Pathfinding`. Wang 1.0.11 and BlackEngine >=0.5.0 are explicit package requirements.

当前独立合成验收：官方 Wang 1.0.11 Linux x64（限定 experimental），CWANG=0。源码提交 `0531708d406f8cc05a6fc1bc2098371fce5cb783`，tree `9e21ca9f80217bde3049508612bdfe7d70b61231`；[run 52766028379](https://github.com/neko233-com/BlackEngine/actions/runs/52766028379)，证据归档 16,979 字节，SHA256 `7506539fc63070ff3af65e47f9c1f32e9d9ccf2b0efd36549cb1b4a0df104d36`。 严格所有权 0 诊断，Source/WBC/native 各 2/2，无失败/不支持；不代表整个引擎联测或其他平台。
