# BlackEngine-Tween

[English](README.md) | **中文**

专为 BlackEngine 打造的游戏引擎级补间运行时。SoA 槽位、预分配容量、唯一标识、缓动函数、循环模式、按 owner/tag 批量销毁与完成监听器，面向每帧游戏循环，避免逐补间堆分配。

属于 `BlackEngine-*` 游戏引擎专属库家族。资源校验依赖 `wang-json`（`wjson`）。

## 特性

- 预分配 SoA `World` 与不透明 `int64` 标识
- 缓动 `EASE_LINEAR`、`EASE_QUAD_IN/OUT/IN_OUT`、`EASE_CUBIC_IN/OUT/IN_OUT`、`EASE_BACK_OUT`、`EASE_BOUNCE_OUT`
- 循环模式 `LOOP_ONCE`、`LOOP_REPEAT`、`LOOP_PINGPONG`、`LOOP_FOREVER`
- `Kill`、`KillByOwner`、`KillByTag`、`Pause`、`Resume`、`Complete`
- `Update(dt)` 与固定步长 `UpdateFixed(step, count)`
- `Listener` 接口：`OnTweenComplete`、`OnTweenLoop`
- 通过 `wjson` 校验 JSON manifest 与默认缓动资源

## 目录结构

```
BlackEngine-Tween/
├── wang.toml
├── src/
│   ├── Lib.wang          # 运行时 API（入口）
│   ├── Resources.wang    # 资源校验（wjson）
│   └── resources/        # 库默认资源
│       ├── manifest.json
└── tests/
    ├── Tween.test.wang
    ├── Resources.test.wang
    ├── Fixture.test.wang
    └── resources/        # 仅测试使用的夹具资源
```

## API 概览

- `New(capacity)`、`Capacity(w)`、`ActiveCount(w)`、`PendingCompleted(w)`
- `Add(w, from, to, duration, delay, ease, loopMode, loops, owner, tag) -> handle`
- `Value(w, handle)`、`IsAlive(w, handle)`、`SlotOf(handle)`
- `SampleEase(ease, t)`、`Lerp(a, b, t)`
- `DrainCompleted(w)`

完整签名与类字段见 `src/Lib.wang`。

## 资源说明

`src/resources/manifest.json`（库清单）与 `src/resources/default-easings.json`（默认缓动表）。测试夹具独立放在 `tests/resources/sample-tween.json`。

## 句柄和推进约定

这个独立可选包以 `New(capacity)` 显式建立池。容量上限为 65536；超限拒绝，低于 1 按 1 处理。普通单值动画可使用引擎内置的非池化 Curve。

- 保留各自由函数调用方式。正数句柄是当前进程内的唯一标识，失败返回 0。旧编码不能跨版本使用。不要保存到存档、通过下标拼接或把数字截断成浮点数。调用 `SlotOf` 仅查看位置，操作前用 `IsAlive` 检查对应 World。
- 一个 World 只由一个持有者推进和写入。其他任务把标识传回持有者再取消，不可并发写同一 World。标识不参与回放数值的比较。监听器由 World 保留，不应长期强引用自己的 World。
- 回调可以取消、完成或新建动画。新动画从下次更新开始；嵌套更新返回 0。循环回调中的暂停停在新一轮起点，丢弃本次剩余时间。完成回调可清空完成队列，更新返回值仍为完成次数。
- `LOOP_ONCE` 只播一次。无限重复的回调剩余次数为 -1。单次更新中每个动画跨过超过 1024 次循环时只通知最后一次，时间、方向和终值仍计入全部循环。非有限输入拒绝，零时长在延迟结束时只完成一次。

## 构建与测试

```bash
# VM 测试
wang test tests/Tween.test.wang
wang test tests/Resources.test.wang
wang test tests/Fixture.test.wang

# native 测试
wang test --native tests/Tween.test.wang
wang test --native tests/Resources.test.wang
wang test --native tests/Fixture.test.wang
```

需要 Wang CLI（`wang`），并会拉取 `https://github.com/neko233-com/wang-json` 依赖（tag `v0.1.0`）。

## 许可证

见 `LICENSE`。
