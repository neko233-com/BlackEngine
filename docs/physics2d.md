# physics2d — BlackEngine 定点 2D 物理

纯 Wang，无宿主 FFI。权威状态全部 `int64` Q16.16 定点；`float64` 只出现在
`QFromFloat`（夹具录入）与 `QToFloat`（诊断/渲染插值），**不参与模拟决策**。
无顶层 `var`、无 `gc.collect`、无墙钟、无随机源、无浮点取模。

文件：`src/physics/Physics2d.wang`、`tests/Physics2d.test.wang`。
`PhysicsCore.wang` 与 `SpatialIndex.wang`（当前唯一源码位于 `packages/BlackEngine-SpatialIndex/src/SpatialIndex.wang`）在本模块创建时不存在，因此最小
AABB 均匀网格 broadphase、数学基元、接触结构均自带；未改动任何只读文件。

## Q 格式与 tick

- `Q = 65536`（`FixedScale()`）。世界坐标 1.0 = raw 65536。
- `QMul(a,b) = a*b/Q`，`QDiv(a,b) = a*Q/b`；`QSqrt` 为整数牛顿迭代，
  `QSin/QCos/QAtan/QAtan2` 为定点多项式，全部可跨端逐位一致。
- 唯一入口 `Step(world, dt_ticks) -> bool`。`dt_ticks` 为整数 tick，
  合法区间 `[1, 60]`（60 tick = 1 秒）；固定步长 `dt = dt_ticks*Q/60`。
  非法 tick 显式返回 false 并写 `world.error`，不静默降级。
- `frame_hash` (`FrameHash(world)` / `WorldHash(world)`) 直接对定点 raw
  状态做整数多项式哈希，无需量化，解释器/native 双端一致。

## 公开 API（PascalCase）

| 区域 | 函数 |
|---|---|
| 基元 | `QFromFloat`, `QToFloat`, `QMul`, `QDiv`, `QSqrt`, `QSin`, `QCos`, `QAtan`, `QAtan2`, `P2New/Add/Sub/Scale/Neg/Dot/Cross/Len/LenSq/Norm/Rot/Right` |
| 形状 | `ShapeCircleNew`, `ShapeBoxNew`, `ShapePolygonNew`（凸性校验，拒绝非法）, `ShapeCapsuleNew`, `ShapeWorld`（写入调用方预分配表）, `ShapeAABB` |
| 刚体 | `RigidBody2D`, `BodyNew`, `BodyApplyForce/Torque/Impulse`, `BodySetVelocity`, `BodyWake`, `BodyWorldAnchor`；`Static/Kinematic/Dynamic`，mass/inertia、pos/angle、lin/ang velocity、force/torque、CCD、sleep 均为显式字段 |
| Broadphase | `BroadphaseNew`, `BroadphaseBuild`：自带 AABB 网格；候选对按 `(min id, max id)` 排序去重，稳定 |
| Narrowphase | `Narrowphase`：Circle-Circle、Circle-Polygon、Polygon-Polygon SAT + 边裁剪、Capsule-Capsule/Circle/Polygon；接触点按 separation 再坐标排序 |
| 求解器 | 顺序冲量：速度迭代（法向 + 库仑摩擦）、按世界位置匹配的 warm starting、恢复系数（每步采样一次）、位置迭代；sleep 由连续 tick 计数触发 |
| 关节 | `JointNewRevolute`, `JointNewDistance`, `JointNewPrismatic`；`WorldAddJoint` 校验 id |
| CCD | 简化射线扫描：对 `ccd=true` 的快速动态体求最早命中比例，缩短本 tick 步长 |
| 事件 | 整数 id 队列：`EventPush/Count/TypeAt/BodyAAt/BodyBAt/Clear`；`Begin/End/TriggerBegin/TriggerEnd`，无函数指针；顺序由稳定 pair 序决定 |
| 射线 | `Raycast`, `RaycastBody`, `RayHit`（最近命中、分数、点、法线、body id） |
| 世界 | `WorldNew`, `WorldAddBody`, `WorldFindBody`, `Step`, `FrameHash`/`WorldHash` |
| 回放/同步 | `WorldSnapshotTake`, `WorldSnapshotRestore`, `WorldSnapshotInterpolate`, `SnapshotHash` |
| Editor 预览 | `WorldDraw`, `WorldPreviewStep`（直接画到 `image.Image`，无需启动游戏）；回滚 = `WorldSnapshotRestore` |

`PhysicsWorld` 持有全部 scratch（世界顶点/法线表、接触表、网格桶），
调用方持有并显式传参，无全局可变单例。

## 确定性保证

1. tick 是唯一时间源；`Step` 不读时钟/随机。
2. 候选对排序去重；流形按 pair 注册序生成；接触点与事件按稳定规则排序。
3. warm starting 按接触点**世界位置**匹配，不依赖排序后的索引。
4. `frame_hash` 只用定点 raw 整数，无浮点格式化和量化误差。

## 测试证据

```powershell
. ./tools/wang.ps1
$w = Get-Wang
& $w test tests\Physics2d.test.wang -j 4 -v          # 解释器
& $w test tests\Physics2d.test.wang -j 4 -v --native # native AOT
```

本机实测（15/15 双端全绿）：

- `free_fall`: 12 tick 后 `vy = -1.9995`（`a*t = -2.0`）。
- `bounce`: 最低 `y = 0.4427`，反弹最大 `vy = 4.5322`（e=0.8）。
- `stack`: 下箱 `y=0.4862`，上箱 `y=1.4674`，`vy≈-0.0005`。
- `friction`: 滑动 `3.0 -> 0.0427`，无反向过冲。
- `trigger`: `begin=1, end=1`（整数 id 事件）。
- `joint_distance`: 长度 `2.00032`；`joint_revolute`: 锚点间隙 `0.0360`。
- `ccd`: 60 单位/秒物体停在 `x=-0.0502`，未穿墙。
- `raycast`: 最近 body id=1，命中 `x=2.0`，法线 `-1.0`。
- `capsule`: 1 个流形、接触点存在。
- `editor preview`: 画到 64×32 image，1983 次落笔、128 个亮像素、`tick=3`。
- `frame_hash`: 双跑 `1345076444 == 1345076444`；解释器与 native 双端同一数值。
- `tick replay`: 快照 tick=10 后重放 30 tick，`1514434252 == 1514434252`。
- `snapshot interpolation`: Q 中点精确（误差 <=2 raw），tick 中点=5。
- 非法参数：零半径/负尺寸/非凸多边形/`dt_ticks=0`、`61`、重复 id 全部显式拒绝。

## [planned]

- 真软体（soft body / 形变体）[planned]
- 关节马达与电机（joint motor）[planned]
- 复杂多边形自动分解（concave decomposition）[planned]
- 与 `Component` / `Prefab` 的接线留给整合者：本模块只提供纯世界 API，
  不直接依赖场景/实体系统，避免车道耦合。

## 网络三态

帧同步：重放 tick + 输入即可复现 `frame_hash`（见 replay 测试）。
状态同步：`WorldSnapshotTake` 产生定点快照，`WorldSnapshotInterpolate`
在快照之间做定点插值；单机是帧同步的特例。所有输入/事件队列按注册序，
不依赖哈希遍历顺序。