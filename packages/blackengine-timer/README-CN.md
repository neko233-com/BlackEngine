# BlackEngine-Timer

[English](README.md) | **中文**

BlackEngine 整数毫秒确定性计时器运行时：一次性与重复计时器、按 owner 暂停、全局暂停、时间缩放（0..1000%）、暂停与校验错误、带累计时间戳的触发事件、JSON 配置。

属于 `BlackEngine-*` 游戏引擎专属库家族。JSON 解析与资源校验依赖 `wang-json`（`WangJson`）。

## 特性

- 计时器条目字段：`Owner`、`Kind`（`once`/`repeat`）、`IntervalMs`、`RemainingMs`、`FiredCount`、`Paused`、`Alive`
- `Once(owner, delayMs)`、`Repeat(owner, intervalMs, initialDelayMs)`、`Cancel`、`IsActive`、`Remaining`、`ActiveCount`、`Find`
- `Pause`、`Resume`、`SetOwnerPaused(owner, paused)`、`PauseAll`、`IsPausedAll`
- `SetTimeScale(percent)` 范围 0..1000；`Update(dtMs)` 按缩放后的时间推进，到点触发计时器（重复计时器单次更新可触发多次）并返回触发次数
- `DrainEvents` 返回 `TimerEvent { TimerId, Owner, Kind, Count, AtMs }`；`ElapsedMs` 记录累计缩放时间
- `LoadConfig` 读取 `timeScalePercent` 与 `timers[]`（`kind`、`owner`、`delayMs`/`intervalMs`/`initialDelayMs`）；错误通过 `LastError` 返回（`invalid_json`、`not_object`、`missing_timers`、`bad_timer_kind`、`bad_delay`、`bad_interval`、`bad_scale`）

## 目录结构

```
BlackEngine-Timer/
├── wang.toml
├── LICENSE
├── README.md
├── README-CN.md
├── src/
│   ├── Lib.wang          # 运行时 API（入口）
│   ├── Resources.wang    # manifest/config 校验（WangJson）
│   └── resources/        # 库自带的默认资源
│       ├── manifest.json
│       └── default-timers.json
└── tests/
    ├── Timer.test.wang
    ├── Resources.test.wang
    ├── Fixture.test.wang
    └── resources/        # 仅测试用夹具（不随默认资源发布）
        └── sample-timers.json
```

## API 概览

- `New`、`Find`、`Once`、`Repeat`、`Cancel`、`IsActive`、`Remaining`、`ActiveCount`
- `Pause`、`Resume`、`SetOwnerPaused`、`PauseAll`、`IsPausedAll`、`SetTimeScale`
- `Update`、`DrainEvents`、`LoadConfig(box, json)

## 资源与测试

- 默认资源：`src/resources/manifest.json`、`src/resources/default-timers.json`；测试夹具：`tests/resources/sample-timers.json`
- 测试：`Timer.test.wang`（3）、`Resources.test.wang`（1）、`Fixture.test.wang`（1）
- 全部测试在 VM 与 native 模式均通过（`wang test` / `wang test --native`）
- 在库根目录执行：

```bash
wang test tests/Timer.test.wang
wang test --native tests/Timer.test.wang
```

## 许可证

见 `LICENSE`。

## Wang / BlackEngine 兼容

要求Wang **1.0.11**，声明BlackEngine **>=0.5.0**；v3锁定WangJson公开提交 `773cb30ac82968053c8108b3193bffce6f522b84`。原3测试文件实际官方Mac ARM64 CWANG=0严格所有权零诊断，Source VM/WBC各 **5/5**；同一源码独立Linux x64 native **5/5**（[run52809193871](https://github.com/neko233-com/BlackEngine/actions/runs/52809193871)）。不可变[组件源码发布v0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/blackengine-timer-v0.1.0)等于ec915892，实际6子目录安装使用同树共享标签 `mono-gameplay-v0.1.0`，严格266/10零诊断且Source集成marker通过（[run52812762406](https://github.com/neko233-com/BlackEngine/actions/runs/52812762406)）。消费者用非保留PascalCase别名（GameTimer而非Timer）。仅此单仓模块源码/共享安装图验证，不声称每个组件标签重复安装、完整引擎或其他平台。
