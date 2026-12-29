# VirtualCamera / CameraBrain（对标 Cinemachine）

状态账本口径见 `docs/unity-parity.md`。本文件记录语义、确定性与验收数字。

## 1. 能力状态

| 能力 | 状态 | 证据 |
|---|---|---|
| 跟随 + 每轴阻尼（临界阻尼 SmoothDamp） | done | `tests/VirtualCamera.test.wang` 16/16（解释器 + native AOT） |
| 帧率无关（30 fps 一步 vs 60 fps 两步） | done | 测试 `SmoothDampConvergesAndIsFrameRateIndependent`，误差 < 0.01 |
| Dead zone（目标在框内相机不动，出框贴边跟随） | done | `DeadZoneHoldsThenFollowsEdge` |
| 优先级切换 + 时间混合（smoothstep/linear/ease in/out） | done | `PrioritySwitchBlendsOverTime`，t=0.5 时位置恰为中点 |
| Impulse 抖动（叠加 + 确定性衰减） | done | `ImpulseIsAdditiveAndDecays` |
| Noise（确定性 value-noise 扰动，seed/amplitude/frequency 可配，可开关） | done | `NoiseDisabledSamplesZero` / `NoiseIsDeterministicAndBounded` / `NoiseSeedChangesOutput`：幅度限幅、seed 改变输出、同输入两次采样逐位相等 |
| ClearShot（当前 shot → 目标 shot 定时平滑混合，可中断重算） | done | `ClearShotBlendsToTargetOverTime` / `ClearShotInterruptResumesFromCurrent` / `ClearShotZeroDurationSnaps` |
| StateDriven（状态键注册/切换，缺省显式回退 fallback） | done | `StateDrivenRegistersSwitchesAndFallsBack` |
| Timeline（时间戳 keyframe 采样，越界 clamp，跳转可重算，稳定排序） | done | `TimelineSamplesClampsAndReplaysJumps` / `TimelineEmptyReturnsDefaultShot` |
| 双跑逐位一致 | done | `TwoRunsAreBitIdentical`（60 帧）+ `TwoRunsAreBitIdenticalExtended`（brain + noise + clearshot + timeline 30 帧，float 累加完全相等） |
| 正交相机输出 | partial | `Shot.ortho/ortho_size` 已带；软件光栅已有独立正交 2D 路径（`RenderOrtho`），但 `scene.Camera` 无 ortho/ortho_size 字段、`RenderScene` 入口固定透视，正交 shot 到不了主渲染路径；改动跨出相机库限定文件，本轮未做 |
| 与编辑器/游戏接线 | blocked | 库已可用；`game/Mario.wang` 跟随相机保持原样，阻塞点见 §5 |

## 2. 语义

- **VirtualCamera**：纯数据组件。`follow + offset` 是期望机位，`look_at + aim_offset` 是期望朝向点。
- **阻尼**：每轴独立的临界阻尼弹簧（Game Programming Gems 4 SmoothDamp），指数项用三阶有理近似，任意 `dt` 稳定。`damping <= 0` 表示瞬移。
- **Dead zone**：以当前机位为框中心的世界单位矩形。目标在框内时机位不动；出框时机位移动，使目标恰好落在框边（不是越过框）。
- **优先级**：`BrainTick` 每帧选 `active` 中 priority 最高者（并列取先加入者）。切换时把上一帧 `Shot` 作为混合起点，按 `blend_time / blend_style` 过渡。
- **Impulse**：加性偏移，只影响输出位置，不影响 look；每 tick 乘 `(1 - dt * impulse_decay)`，下限 0。
- **Noise**：每轴独立的 1D value noise（晶格哈希 + smoothstep 插值），偏移 = `amplitude × (noise − 0.5) × 2`，逐轴限幅。无墙钟、无 RNG：`(profile, t) → 偏移` 是纯函数；`seed` 改变轨迹。默认关闭，关闭时采样恒为零向量。
- **ClearShot**：纯定时混合状态机。`Start` 显式传入当前可见 shot 作为 `from`，中断旧混合时从该机位续接；`Update` 按 `style`（linear/ease_in/ease_out/smooth）推进，时长耗尽落到目标 shot。不写全局状态，输出是 `(state, dt)` 的纯函数。`duration <= 0` 直接瞬移。
- **StateDrivenCamera**：状态键 → VirtualCamera 注册表。`Select` 命中已注册键才切换；未知键进入显式 missing 状态，`Active()` 回退到构造时传入的 fallback 相机。
- **Timeline**：`(time, Shot)` keyframe 序列。新增按键插入排序（等时间戳保持插入序，稳定）；采样越界 clamp 到首/末 key；任意时间戳可重复采样，单调步进或跳转都重算出同一 shot。
- **确定性**：无墙钟、无随机源；相同输入序列两次运行结果逐位相等（实测）。

## 3. 用法

```wang
import "camera/VirtualCamera.wang" as vcam;

const b = vcam.BrainNew();
const follow = vcam.VcamNew(1, "Follow");
vcam.VcamSetFollow(follow, player_pos);
vcam.VcamSetLookAt(follow, player_pos);
vcam.VcamSetOffset(follow, bmath.V3(0.0, 2.0, 5.0));
vcam.VcamSetDamping(follow, 0.25, 0.25, 0.25);
vcam.VcamSnap(follow);
vcam.BrainAdd(b, follow);

// 程序化抖动（可选）
const n = vcam.NoiseNew(7);
vcam.NoiseSetEnabled(n, true);
vcam.NoiseSetAmplitude(n, 0.15, 0.15, 0.0);
vcam.NoiseSetFrequency(n, 2.0, 2.0, 2.0);
follow.noise = n;

// 每帧
const shot = vcam.BrainTick(b, dt);
const cam = vcam.ShotToCamera(shot);
```

ClearShot（开场/过场混合，可中断）：

```wang
const cs = vcam.ClearShotNew(start_shot);
vcam.ClearShotStart(cs, start_shot, end_shot, 1.0, "smooth");
// 每帧
const shot = vcam.ClearShotUpdate(cs, dt);
// 中途改目标：从当前可见 shot 重新 Start 即中断旧混合
vcam.ClearShotStart(cs, current_shot, new_target, 0.5, "linear");
```

StateDriven（idle / run / fall 等状态机位）：

```wang
const sd = vcam.StateDrivenNew(fallback_vcam);
vcam.StateDrivenRegister(sd, "idle", idle_vcam);
vcam.StateDrivenRegister(sd, "run", run_vcam);
vcam.StateDrivenSelect(sd, "run");
const shot = vcam.StateDrivenShot(sd);   // 未知键回退 fallback
```

Timeline（过场 keyframe 机位）：

```wang
const tl = vcam.TimelineNew("linear");
vcam.TimelineAdd(tl, 0.0, shot_a);
vcam.TimelineAdd(tl, 1.0, shot_b);
vcam.TimelineAdd(tl, 2.0, shot_c);
const shot = vcam.TimelineSample(tl, time);
```

## 4. 性能口径

每帧 tick 只做标量算术与字段写入：不分配 List、不创建对象、无字符串拼接（`BrainStats` 除外，调试用）。ClearShot / StateDriven / Timeline 的状态对象为常驻堆节点；Timeline 仅在新增 key 后首次采样时做一次插入排序。

## 5. 接线阻塞点（Mario）

`src/game/Mario.wang` 的 `UpdateCamera(cam, p, dt) -> scene.Camera` 本轮保持原样，未接入 VirtualCamera：

1. **状态无处安放**：现有相机是无状态指数 lerp；VirtualCamera 的弹簧状态（pos/vel）需要常驻容器，而 `PlayerState` 没有相机状态字段，公开签名也不携带 vcam 状态。接入必须改公共 API 并给调用方（`RunMario.wang`）传新状态结构。
2. **画面指纹未基线化**：现有 lerp 曲线是 `RunMario` probe 渲染帧/回放哈希的一部分；换成 SmoothDamp 弹簧瞬态不同，未重新基线化前会挪动 probe 像素与哈希。
3. 现有 Mario 测试（`GamePhysics.test.wang`，7/7 双端）只覆盖 `StepPlayer`，不触碰 `UpdateCamera`；按不强行破坏原则 deferred，待相机状态容器落地、probe 指纹重测后再接。

## 6. 余项

- 编辑器面板接线（VirtualCamera 属性编辑、StateDriven/Timeline 轨道可视化）。
- 正交 shot 贯通主渲染路径：`scene.Camera` 扩 ortho/ortho_size 字段，`RenderScene` 按 ortho shot 走正交投影（跨渲染 lane，需另立改动）。
- Cinemachine 其余模块：Collision 障碍消隐、Freelook 三轴转盘等，尚未评估。
