# wang-fixed

[English](README.md) | 简体中文

纯 Wang Q16.16 定点数学、Vec2 与三角函数。

## API

- `FromFloat/ToFloat`、`Add/Sub/Mul/Div` 定点运算
- `Vec2` 运算与确定性 `Sin/Cos` 查表
- 纯整数实现，适合帧同步与回放

## 测试

```bash
wang check packages/wang-fixed --ownership
wang test packages/wang-fixed --strict
wang test packages/wang-fixed --wbc --strict
wang test packages/wang-fixed --native --strict
```
