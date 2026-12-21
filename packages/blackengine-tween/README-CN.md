# BlackEngine-Tween

[English](README.md) | **中文**

专为 BlackEngine 打造的游戏引擎级补间运行时。SoA 槽位、预分配容量、世代句柄、缓动函数、循环模式、按 owner/tag 批量销毁与完成监听器，面向每帧游戏循环，避免逐补间堆分配。

属于 `BlackEngine-*` 游戏引擎专属库家族。资源校验依赖 `wang-json`（`wjson`）。

## 特性

- 预分配 SoA `World` 与世代 `int64` 句柄（`slot * 1048576 + gen`）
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
