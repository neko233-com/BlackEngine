# VirtualCamera / CameraBrain（对标 Cinemachine）

状态账本口径见 `docs/unity-parity.md`。本文件记录语义、确定性与验收数字。

## 1. 能力状态

| 能力 | 状态 | 证据 |
|---|---|---|
| 跟随 + 每轴阻尼（临界阻尼 SmoothDamp） | done | `tests/virtual_camera.test.wang` 6/6（解释器 + native AOT） |
| 帧率无关（30 fps 一步 vs 60 fps 两步） | done | 测试 `smooth_damp_converges_and_is_frame_rate_independent`，误差 < 0.01 |
| Dead zone（目标在框内相机不动，出框贴边跟随） | done | 同上 6 用例之一 |
| 优先级切换 + 时间混合（smoothstep/linear/ease in/out） | done | 优先级 0→10 切换，t=0.5 时位置恰为中点 |
| Impulse 抖动（叠加 + 确定性衰减） | done | `impulse_is_additive_and_decays` |
| 双跑逐位一致 | done | `two_runs_are_bit_identical`（60 帧 float 累加完全相等） |
| 正交相机输出 | partial | `Shot.ortho/ortho_size` 已带；软件光栅器只有透视，`shot_to_camera` 保留透视字段 |
| 与编辑器/游戏接线 | planned | 库已可用，尚未替换 `game/mario.wang` 的跟随相机 |
| Noise / ClearShot / StateDriven / Timeline | planned | Cinemachine 其余模块面 |

## 2. 语义

- **VirtualCamera**：纯数据组件。`follow + offset` 是期望机位，`look_at + aim_offset` 是期望朝向点。
- **阻尼**：每轴独立的临界阻尼弹簧（Game Programming Gems 4 SmoothDamp），指数项用三阶有理近似，任意 `dt` 稳定。`damping <= 0` 表示瞬移。
- **Dead zone**：以当前机位为框中心的世界单位矩形。目标在框内时机位不动；出框时机位移动，使目标恰好落在框边（不是越过框）。
- **优先级**：`brain_tick` 每帧选 `active` 中 priority 最高者（并列取先加入者）。切换时把上一帧 `Shot` 作为混合起点，按 `blend_time / blend_style` 过渡。
- **Impulse**：加性偏移，只影响输出位置，不影响 look；每 tick 乘 `(1 - dt * impulse_decay)`，下限 0。
- **确定性**：无墙钟、无随机源；相同输入序列两次运行结果逐位相等（实测）。

## 3. 用法

```wang
import "camera/virtual_camera.wang" as vcam;

const b = vcam.brain_new();
const follow = vcam.vcam_new(1, "Follow");
vcam.vcam_set_follow(follow, player_pos);
vcam.vcam_set_look_at(follow, player_pos);
vcam.vcam_set_offset(follow, bmath.v3(0.0, 2.0, 5.0));
vcam.vcam_set_damping(follow, 0.25, 0.25, 0.25);
vcam.vcam_snap(follow);
vcam.brain_add(b, follow);

// every frame
const shot = vcam.brain_tick(b, dt);
const cam = vcam.shot_to_camera(shot);
```

## 4. 性能口径

每帧 tick 只做标量算术与字段写入：不分配 List、不创建对象、无字符串拼接（`brain_stats` 除外，调试用）。
