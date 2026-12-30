# wang-timerwheel

[English](README.md) | 简体中文

确定性哈希时间轮（Tick 时钟）。

## API

- `New` 指定槽位数量与 tick 时长
- `Add`/`Cancel`/`Pending` 定时器管理
- `AdvanceTicks`/`AdvanceMs` 按到期顺序触发并返回 id

## 测试

```bash
wang check packages/wang-timerwheel --ownership
wang test packages/wang-timerwheel --strict
wang test packages/wang-timerwheel --wbc --strict
wang test packages/wang-timerwheel --native --strict
```

## Wang / BlackEngine 源码验证

Wang **1.0.11**，BlackEngine **>=0.5.0**，独立模块版本0.1.0。官方Linux x64 CWANG=0 [运行52821686902](https://github.com/neko233-com/BlackEngine/actions/runs/52821686902) 原模块测试Source/WBC/native各2/2。独立安装[共享源码标签](https://github.com/neko233-com/BlackEngine/tree/mono-fixed-noise-wheel-v0.1.0) 精确70ba1a217f455ce5edfb4b61289d211388c07619，Linux x64严格43/4零诊断及联合Source代表性用例通过（[运行52823311827](https://github.com/neko233-com/BlackEngine/actions/runs/52823311827)，v3锁67ba7453及原始凭据e6def116），[组件发布 wang-timerwheel-v0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/wang-timerwheel-v0.1.0) 同一源码。不声称逐模块独立重装、完整引擎、物理设备或其他平台。
