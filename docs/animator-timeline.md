# Timeline + Animator（纯 Wang，确定性）

`packages/BlackEngine-Timeline/src/Timeline.wang` 与 `packages/BlackEngine-Animator/src/Animator.wang` 是可选叶子库：
`main.wang` 不导入，不使用即零字节进入产物。二者都不依赖时钟、随机源或全局可变变量；
`(state, dt, input) -> state` 由整数参数完整决定，同一序列双端逐位一致。

## 与 Unity Animator / Timeline 的关键差异

Unity Animator 的历史包袱在这里**不存在**，不是"更温和的实现"：

| Unity 行为 | 本实现 |
|---|---|
| 默认状态 / Any State / 隐式入口 | 没有。`ControllerNew(machine, initial_state)` 必须显式给出初始状态 id，越界直接 `ok=false`。 |
| 隐藏层权重、默认层、层间隐式叠加 | 没有。`layer_weights: List<int64>` 是显式权重队列；层混合由 `AnimatorBlendLayers` 按权重归一化完成，权重为 0 的层不参与。 |
| 不可控过渡曲线（Transition Curve / Fixed Duration / 插值不可见） | 没有。`blend_ms` 是显式 blend window，剩余时间 `crossfade_left_ms` 可查询；混合值由整数 lerp + 最短路径角度算出。 |
| 过渡动作 / 动画间跳到第一帧造成 snapping | 没有过渡动作。相位对齐把入站 clip 的播放头设为出站 clip 的归一化相位；旋转走最短角差；blend window 内两 clip 同时在 pose 里。 |
| 函数指针 / 回调作为状态条件 | Wang 无函数指针。条件是 `predicate id + arg_key + arg_value`，由 `predicate_holds` 的 if 链解释；未知 id 属于非法条件，被拒绝并计数。 |
| 隐式参数黑板上类型混杂 | `params: Map<string,int64>`，外部 `input: Map<string,int64>`，全部定点整数。 |

## Timeline [implemented]

- `Track`：键帧 `time_ms`（int64，毫秒）与 `value`（int64，1/1000 定点），时间严格递增；`TrackSample` 线性插值，范围外钳制。
- `TimelineState`：`time_ms` / `loop` / `speed`（1/1000 倍速，可为负）/ 完成的圈数；`TimelineAdvanceWithEvents` 推进播放头并写入跨过的整数事件 id。
- `EventTrack`：整数事件 id，无回调；`EventSample` 是按时间的 step 采样，`TimelineEventAt` 读本步跨过的事件。
- 多轨叠加：`TimelineSample` 把每条 Track 的值写进调用方预分配列表；`TimelineSampleSum` 按每条轨的显式 `weight`（0..1000）求和。
- 纯函数：所有时间/值运算都是整数；没有 `Math.Sin/Cos` 之类的跨端差异源。

## Animator [implemented]

- `AnimationClip`：`(bone, property)` 通道 + 定点关键帧（x/y/z/angle）。`ClipAddChannel` 校验长度与单调时间，错误写进 `clip.error`（不静默丢弃）。
- `AnimatorStateMachine`：显式状态节点（id / name / clip / loop）与显式转移列表。
- 谓词 id 表（`PredXxx()` getter 暴露，避免 native AOT 跨 import 常量解析问题）：
  `0 always`、`1 param==v`、`2 param>v`、`3 param<v`、`4 input==v`、`5 input>v`、
  `6 input<v`、`7 param!=0`、`8 input!=0`、`9 param==0`、`10 input==0`、`11 never`。
- `AnimatorController`：`params: Map<string,int64>`、`layer_names` / `layer_weights`（显式队列）、`current`、`previous`、`crossfade_left_ms` / `crossfade_total_ms`、`transition_count` / `rejected_count`。
- `AnimatorState`：当前播放头、出站冻结播放头、三个预分配 pose（输出 / 出站 scratch / 入站 scratch）。
- `AnimatorUpdate(st, ctrl, dt_ms, input)`：求 `NextState` → 非法条件拒绝（未知谓词或越界目标时 `rejected_count += 1` 且写 `ctrl.error`）→ 相位对齐 → 推进播放头 → 衰减 blend window → 采样混合 pose。blend window 未结束且转移 `interruptible=false` 时不响应新转移。
- `NextState(ctrl, input)` 是无副作用查询；同一 input 连查两次结果一致，不改变 `current`。
- `AngleDeltaFixed` / `AngleMixFixed`：角度差归一到 `(-180000, 180000]`（1000 = 1°），`AngleMixFixed(179000, -179000, 500) == 180000`，不走 0° 的远路。
- 相位对齐实测：`idle(dur=1000)` 在 400ms 转到 `run(dur=800)`，入站播放头 = `400*800/1000 = 320`；blend window 200ms 内出站播放头冻结在 400ms，混合权重按剩余时间线性变化，无 snap。

公开 API 全部 PascalCase。内部辅助（div_round / wrap_angle / sample_channel_into 等）不对外。

## 使用面

```wang
import "../packages/BlackEngine-Timeline/src/Timeline.wang" as TimelineModel;
import "../packages/BlackEngine-Animator/src/Animator.wang" as AnimatorModel;

// Timeline
const tr = TimelineModel.TrackNew("root.x", [0, 500, 1000], [0, 5000, 10000]);
const timeline = TimelineModel.TimelineNew(1000);
TimelineModel.TimelineAdd(timeline, tr);
TimelineModel.TimelineSetEvents(timeline, TimelineModel.EventTrackNew([200, 700], [11, 22]));
const st = TimelineModel.TimelineStateNew(1000, true, 1000);
TimelineModel.TimelineAdvanceWithEvents(st, timeline.events, 400);
const v = TimelineModel.TimelineSampleSum(timeline, st); // 4000（weight 默认 1000）

// Animator
const m = AnimatorModel.MachineNew();
const idle = AnimatorModel.MachineAddNode(m, "idle", clip_idle, true);
const run  = AnimatorModel.MachineAddNode(m, "run", clip_run, true);
AnimatorModel.MachineAddTransition(m, idle, run,
    AnimatorModel.PredParamEquals(), "go", 1, 200, true, false);
const ctrl = AnimatorModel.ControllerNew(m, idle);
const state = AnimatorModel.AnimatorStateNew(m);
const input: Map<string, int64> = Map.New();
AnimatorModel.ControllerSetParam(ctrl, "go", 1);
AnimatorModel.AnimatorUpdate(state, ctrl, 16, input);
const next = AnimatorModel.NextState(ctrl, input); // 显式可查询
const pose = AnimatorModel.AnimatorPose(state);
```

2D 与 3D clip fixture 都在 `tests/Animator.test.wang` 内嵌（不依赖外部资源）：
2D = `idle/run/jump/attack/climb`，3D = `idle/walk/run/climb/vault/aim/fire`。
测试逐步断言状态名、播放头、blend 剩余时间、pose 数值。

## [planned]

- [planned] IK（双骨 / CCD）、根运动（root motion 从 clip 位移提取）、motion matching（特征向量检索）。三者都需要新的数据与检索层，当前明确未实现。
- [planned] 曲线插值（Bezier / 阶梯）、事件携带 payload（当前只有整数 id）、clip 导入器。
- [planned] 给状态机加可视化导出（dot/json）。

## [blocked] / 未验证

- **[blocked] 真模型绑定**：仓库无角色模型 / 骨骼 / 动画资源（只读搜索确认），也没有 FBX/glTF 骨骼导入。当前 clip 是内嵌 fixture 的定点通道，不能声称驱动真实骨架。
- **[blocked] 与 Unity Timeline/Animator 逐帧兼容认证**：无 Unity 运行时与资源，不能声称行为等价；只声称解决上述显式化问题。
- **未验证**：长时间运行（>10^6 帧）的整数溢出边界、真实手柄/键盘输入设备驱动的端到端链路、GPU 侧蒙皮。

未改动 `docs/interface-lock.md`：本模块为新增叶子库，未修改任何既有签名。

## 历史验证证据（2026-12-11，本机 debug 编译器；保留当时路径和范围）

命令（Wang 编译器绝对路径）：

```powershell
. ./tools/wang.ps1
$w = Get-Wang
& $w check src\animation\Timeline.wang
& $w check src\animation\Animator.wang
& $w test tests\Animator.test.wang -j 1 -v
& $w test tests\Animator.test.wang -j 1 --native -v
```

结果：

- `check`：`timeline ok: 1 module(s), 31 function(s), 6 struct(s)`；`animator ok: 1 module(s), 65 function(s), 11 struct(s)`。
- 解释器：`12 passed, 0 skipped, 0 failed, 12 total`。
- native AOT：`12 passed, 0 failed, 0 unsupported, 1 file(s)`。
- 断言覆盖：键帧插值（0/250/500/750/1000ms，钳制）、定点倍速与循环、跨事件 id（含环绕）、双轨加权叠加、clip 通道采样与最短角、状态转移与非法条件拒绝（越界目标 + 未知谓词）、相位对齐 crossfade（400→320ms，pose 160→500→1040）、`phase_align=false` 对照、2D/3D 两套 fixture 状态序列、显式层权重（700/300 混合得 x=700）、双跑逐位一致（trace 长度 165，双端同值）。
## 当前独立包源码阶段

Timeline/Animator 均已移动到独立无依赖包，源码字节完全不变；现有 root tests 的 import 路径更新，旧 alias 由两个编译器 semantic plan 迁移。CinematicRenderer/Preview/PhysicsDebug 以及它们原有测试仅更正真实源码路径；其他 legacy 渲染/GUI 图并未重新验收。当前 Wang1.0.11 Linux x64 [实际验证](https://github.com/neko233-com/BlackEngine/actions/runs/52830172028)：原 24 项 + 每独立包 1 项合计26，各 Source/WBC/native 全通过，strict 0。独立两包同源码分支安装 v3 lock b317b5c2、strict128/3 和实际 API marker；随后同一不可变源码建立 [Timeline0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/timeline-v0.1.0) 与 [Animator0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/animator-v0.1.0)，并非分别重跑 tag。归档 SHA256 e433907b66e16e3b5f95de0d65d8c67870946ce653fd974850c8076409e6a6de。旧 Cinematic/Preview/PhysicsDebug 和物理渲染未重新验收。
