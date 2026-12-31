# BlackEngine-Tween

[English](README.md) | **中文**

专为 BlackEngine 打造的游戏引擎级补间运行时。SoA 槽位、预分配容量、世代句柄、缓动函数、循环模式、按 owner/tag 批量销毁与完成监听器，面向每帧游戏循环，避免逐补间堆分配。

属于 `BlackEngine-*` 游戏引擎专属库家族。资源校验依赖 `wang-json`（`WangJson`）。

## 特性

- 显式创建的 SoA `World` 与不透明的 `int64` UID
- 缓动 `EASE_LINEAR`、`EASE_QUAD_IN/OUT/IN_OUT`、`EASE_CUBIC_IN/OUT/IN_OUT`、`EASE_BACK_OUT`、`EASE_BOUNCE_OUT`
- 循环模式 `LOOP_ONCE`、`LOOP_REPEAT`、`LOOP_PINGPONG`、`LOOP_FOREVER`
- `Kill`、`KillByOwner`、`KillByTag`、`Pause`、`Resume`、`Complete`
- `Update(dt)` 与固定步长 `UpdateFixed(step, count)`
- `Listener` 接口：`OnTweenComplete`、`OnTweenLoop`
- 通过 `WangJson` 校验 JSON manifest 与默认缓动资源

## 目录结构

```
BlackEngine-Tween/
├── wang.toml
├── src/
│   ├── Lib.wang          # 运行时 API（入口）
│   ├── Resources.wang    # 资源校验（WangJson）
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

## 迁移至 0.1.1

只有调用 `New(capacity)` 才会创建池。容量至少为 1，上限为 65,536。每个 World 由一个任务写入。多个任务可以各自管理 World 并传递 UID。所有操作都要传入 `Add` 返回的完整正数 UID，返回 0 表示创建失败。`SlotOf` 仅用于调试。进程重启或重载后请丢弃旧 UID。

`Update(w, seconds)` 返回本次完成数，监听器取走完成队列也不影响计数。回调可以取消或暂停补间。重入更新不推进时间，回调中新建的补间从下一次 Tick 开始推进。单次 Tick 跨过的重复播放次数超过 1,024 时，只通知最后一次。无限循环请选 `LOOP_REPEAT` 或 `LOOP_PINGPONG`，将播放次数设为 `LOOP_FOREVER`。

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

需要 Wang CLI（`wang`），并会拉取 `https://github.com/neko233-com/wang-json` 依赖，版本见 `wang.toml`。

## 许可证

见 `LICENSE`。

## Wang 1.0.11 范围验收

仅迁移 5 个源码/测试文件的导入别名，使用官方 v3 WangJson 锁固定 773cb30；全局原子 UID 发号器与操作顺序、原断言、JSON 资源字节不变。官方语义工具 7 项实际返回 E_REFACTOR_GRAPH，仅按已审核的精确受保护别名范围调整。Mac ARM64 官方编译器 CWANG=0，strict 76/2 无诊断，原 13 项 Source VM / Native 各 13 通过。WBC 原完整图实际 12 通过、1 失败，不是跳过：independent_workers_use_distinct_uids，子进程 E_WBC_TEST_CHILD，4 个任务 E_WBC_COROUTINE_BLOCKING: unsupported cooperative instruction CallBuiltin/38。保留原始证据 93631625 与验收 6d7c92ba；编译器协程限制待处理，不重试、不改发号器或断言。不宣称多线程吞吐、真实并行加速、WBC 全量一致、渲染或设备验收。独立命名 Source 验收实际通过 strict77/3、双世界顺序模型及跨 world 句柄拒绝，官方 v3 锁016c32bf（[验收记录](https://github.com/neko233-com/BlackEngine/actions/runs/52883250785)）。不可变源码标签 [tween-source-v0.1.1](https://github.com/neko233-com/BlackEngine/releases/tag/tween-source-v0.1.1) 固定已验收的 54062c41；不代表再次运行标签测试。WBC 协程缺陷仍待处理。
