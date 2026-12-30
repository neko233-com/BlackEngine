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
