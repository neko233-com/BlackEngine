# wang-replay

[English](README.md) | 简体中文

确定性输入帧回放记录。

## API

- `New`/`Record` 记录 tick、输入 mask 与轴向输入
- `Serialize`/`Parse` 稳定 `R1|seed|...` 文本格式
- `Checksum`/`Verify` SHA-256 校验，`Truncate`/`InputAt` 辅助函数

## 测试

```bash
wang check packages/wang-replay --ownership
wang test packages/wang-replay --strict
wang test packages/wang-replay --wbc --strict
wang test packages/wang-replay --native --strict
```
