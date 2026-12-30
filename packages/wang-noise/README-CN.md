# wang-noise

[English](README.md) | 简体中文

确定性 Value Noise、FBM 与 Worley 噪声。

## API

- `Value2D`/`Fbm2D`/`Worley2D` 带种子确定性采样
- 基于整数哈希，无全局状态
- 输出归一化到 0..1 浮点与定点整数

## 测试

```bash
wang check packages/wang-noise --ownership
wang test packages/wang-noise --strict
wang test packages/wang-noise --wbc --strict
wang test packages/wang-noise --native --strict
```

## Wang / BlackEngine 源码验证

Wang **1.0.11**，BlackEngine **>=0.5.0**，独立模块版本0.1.0。官方Linux x64 CWANG=0 [运行52821686902](https://github.com/neko233-com/BlackEngine/actions/runs/52821686902) 原模块测试Source/WBC/native各1/1。独立安装[共享源码标签](https://github.com/neko233-com/BlackEngine/tree/mono-fixed-noise-wheel-v0.1.0) 精确70ba1a217f455ce5edfb4b61289d211388c07619，Linux x64严格43/4零诊断及联合Source代表性用例通过（[运行52823311827](https://github.com/neko233-com/BlackEngine/actions/runs/52823311827)，v3锁67ba7453及原始凭据e6def116），[组件发布 wang-noise-v0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/wang-noise-v0.1.0) 同一源码。不声称逐模块独立重装、完整引擎、物理设备或其他平台。
