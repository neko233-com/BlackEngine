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

## Wang / BlackEngine 源码验证

Wang **1.0.11**，BlackEngine **>=0.5.0**，独立模块版本0.1.0。官方Linux x64 CWANG=0 [运行52821686902](https://github.com/neko233-com/BlackEngine/actions/runs/52821686902) 原模块测试Source/WBC/native各2/2。独立安装[共享源码标签](https://github.com/neko233-com/BlackEngine/tree/mono-fixed-noise-wheel-v0.1.0) 精确70ba1a217f455ce5edfb4b61289d211388c07619，Linux x64严格43/4零诊断及联合Source代表性用例通过（[运行52823311827](https://github.com/neko233-com/BlackEngine/actions/runs/52823311827)，v3锁67ba7453及原始凭据e6def116），[组件发布 wang-fixed-v0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/wang-fixed-v0.1.0) 同一源码。不声称逐模块独立重装、完整引擎、物理设备或其他平台。
