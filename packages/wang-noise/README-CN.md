# wang-noise

[English](README.md) | 简体中文

确定性 Value Noise、FBM 与 Worley 噪声。

## API

- `Value2D`/`Fbm2D`/`Worley2D` 带种子确定性采样
- 基于整数哈希，无全局状态
- 输出归一化到 0..1 浮点与定点整数

## 测试

```bash
wang test libraries/wang-noise/tests/*.test.wang
wang test --native libraries/wang-noise/tests/*.test.wang
```
