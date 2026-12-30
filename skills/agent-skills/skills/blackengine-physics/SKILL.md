---
name: blackengine-physics
description: BlackEngine 定点物理：共享 physics_core（固定 tick、接触流形、定点材料、Solver、NetSync）、Physics2D（圆 + OBB、顺序冲量、休眠、射线、弹道）与 Physics3D（Q20 定点刚体、碰撞、关节、事件），以及 wang-fixed / wang-spatial 与空间索引。用于 2D/3D 物理、碰撞、射线、确定性模拟。
license: MIT
metadata:
  author: neko233-com
  version: "0.1.0"
---

# BlackEngine 物理

**Related skills:** `blackengine-wang-patterns`、`blackengine-gameplay-frame`、`blackengine-testing`。

权威物理状态 100% 为 `int64` 定点；模拟不读墙钟、不读随机源，`Step` 是纯函数（不修改输入 world）。`float64` 只允许在夹具录入与渲染插值/诊断出现。先读对应模块文档确认定点格式（不同模块 Q 值不同）。

## 1. 模块与入口

| 模块 | 源码 / 包 | 文档 | 要点 |
| --- | --- | --- | --- |
| 共享核心 | `src/physics/PhysicsCore.wang` | `docs/physics-core.md` | 固定 tick、显式接触流形、定点材料、可配置 Solver、帧率解耦、NetSync（Q=1,000,000） |
| 2D 物理 | `src/physics/Physics2d.wang`、`BlackEngine-Physics2D` | `docs/physics2d.md`、`tests/Physics2d.test.wang` | Q16.16，圆 + OBB、顺序冲量、休眠、射线、弹道；无顶层 `var`、无 `gc.collect` |
| 3D 物理 | `src/physics/Physics3d.wang`、`BlackEngine-Physics3D` | `docs/physics3d.md` | Q20（1048576）刚体、碰撞、关节、休眠、事件队列、`FrameHash` |
| 空间查询 | `packages/BlackEngine-SpatialIndex/src/SpatialIndex.wang` | `docs/spatial-index.md` | 宽相候选、AABB、网格；按推荐策略选结构 |
| 调试 | `src/physics/PhysicsDebug.wang` | `docs/physics-debug.md` | 接触/流形诊断，不改变权威状态 |
| 基础数学 | `packages/wang-fixed`、`packages/wang-spatial` | `docs/official-libraries.md` | Q16.16、Vec2、三角函数；AABB/圆/射线 |
| 水/其它 | `packages/BlackEngine-Water/src/Water.wang` | 源码与测试 | 按需使用，不引入第二套模拟时钟 |

## 2. 规则

- **Tick 唯一时间源**：调用方按固定 `dtTicks` 推进（例如 60 TPS）。不要用真实毫秒驱动物理；渲染用累加器插值。
- **纯函数 Step**：3D `Step(world, dtTicks) -> PhysicsWorld` 返回新 world；不要假设入参被修改。
- **确定排序**：候选对按 `(idA, idB)`、接触按 `(idA, idB, featureId)`、事件按注册序，保持插入排序稳定。不要在规则里依赖 Map/哈希遍历顺序。
- **容量与边界**：世界、刚体、接触、事件队列都有上限；越界显式报错，不静默丢弃。
- **过滤**：碰撞层/掩码先于窄相；休眠对象不参与积分，被唤醒后恢复。
- **事件**：接触/触发/休眠事件用队列读取一次（Drain），不在 `Step` 里回调业务逻辑。
- **跨端一致**：同一初始状态 + 同一 tick 序列，VM 与 native AOT 的 `FrameHash` 必须逐位一致。用 `wang test ... --native` 双跑。

## 3. 工作流

1. 先确定使用 `src/physics` 内置实现还是独立包 `packages/BlackEngine-Physics2D` / `Physics3D`；不要两套混用。
2. 写清碰撞层、形状、质量/惯量、材料（摩擦/恢复）与 Solver 迭代设置；与玩法单位统一（定点常量用整数表达）。
3. 写确定性回放测试：初始状态 → 固定 tick 序列 → 断言位置/速度/事件与 `FrameHash` 两次一致。
4. 性能/稳定性改动记录前后数字与场景规模；不要用浮点改定点来“提精度”。

## 4. 验证

```powershell
# 在 BlackEngine 根目录；按模块选对应测试
wang test tests/Physics2d.test.wang -j 2
wang test tests/Physics2d.test.wang -j 2 --native
wang test tests/Physics3d.test.wang -j 2
wang test tests/Physics3d.test.wang -j 2 --native
# 独立包（若已作为包运行）
wang test packages/BlackEngine-Physics2D/tests -j 2
wang test packages/BlackEngine-Physics2D/tests -j 2 --native
```

- 验收要包含：确定性（双跑哈希）、边界（容量满、零质量、非法尺寸拒绝）、休眠/唤醒、事件队列。
- 独立包内测试以包自己的 `README.md` 与 `wang.toml` 为准；跨平台编译结果不能替代目标机实跑。

## 5. 常见坑

| 坑 | 修正 |
| --- | --- |
| 用 `float64` 算位置/速度 | 权威状态用定点；只在渲染插值转 float |
| 在 `Step` 里读时间或随机 | 由调用方传 tick/种子 |
| 修改传入 world 并依赖原地变化 | 3D `Step` 返回新 world；读取返回值 |
| 期望“精确碰撞”但实际是近似 | 物理是游戏级近似；按模块文档的 Solver 迭代与容差设计 |
| 认为 `[partial]` 物理可支撑完整刚体玩法 | 先看 `docs/unity-parity.md` 与模块 README 的能力边界 |

## 引擎文档

`docs/physics-core.md`、`docs/physics2d.md`、`docs/physics3d.md`、`docs/spatial-index.md`、`docs/physics-debug.md`、`packages/BlackEngine-Physics2D/README.md`、`packages/BlackEngine-Physics3D/README.md`。
