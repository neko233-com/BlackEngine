# 物理共享核心 physics_core — 设计与车道边界

状态标签遵循 `docs/interface-lock.md`：`[implemented]` 需本机命令佐证，`[partial]` 写明限制，`[planned]` 仅设计，`[blocked]` 写明缺失能力。

## 1. 定位、交付与硬约束

本模块是 2D / 3D 物理车道**共享的定点数据与调度骨架**，不是完整物理引擎。它把 2026 年现代引擎的四件事落地为结构与接口：确定性固定 tick、显式接触流形、定点材料、可配置 Solver；并按 2026-12-11 新硬规范补齐帧率解耦与 NetSync。

硬约束（全部实测遵守）：

- **权威状态 100% int64 Q 定点**（Q=1_000_000）。模块内无 `float64`；浮点只允许出现在渲染插值/诊断，本模块连渲染插值也用整数 alpha 完成。
- `Step(world, dt_ticks)` 是唯一时间源；不读 `Time.*`、不读随机源；无顶层 `var`、无 `gc.collect`；无函数指针、无位运算、无浮点取模（AOT 明确不支持）。
- 世界、bodies、manifolds、输入队列、事件队列、scratch 全部显式传参（world 持有调用方创建的列表），跨调用不依赖全局可变对象。
- 候选对、接触点、流形、输入、事件、快照一律按稳定 id / 注册序插入排序；不依赖任何哈希遍历顺序。

交付文件（仅此三个；其他文件只读，未执行 git 写操作）：

- `src/physics/PhysicsCore.wang` — 共享核心，公开符号 PascalCase。
- `tests/PhysicsCore.test.wang` — tick replay、双端固定 frame_hash、编辑器落图画哈希等用例。
- `docs/physics-core.md` — 本文件。

**接口冻结状态**：尚未写入 `docs/interface-lock.md`（本车道无权改）。整合者需在冻结契约新增一节；签名以本文件第 3 节为准。

## 2. 共享边界（谁拥有什么）

| 领域 | 本模块 | 2D / 3D 碰撞车道 | 其他车道 |
|---|---|---|---|
| RigidBody / 形状 / 材料 / 接触流形结构 | 拥有 | 只读 / 填充 | 只读 |
| 固定 tick 调度与阶段计数 | 拥有 | 在 if 链分支挂实现 | 只读 |
| broadphase 候选对 | `[implemented]` 暴力 O(n²) 稳定基线 | 替换 `BP_SWEEP_PRUNE` 分支（四叉/八叉/SAP/BVH） | — |
| narrowphase 接触生成 | `[planned]` 仅 id 与 if 链 | 实现 `NP_SAT`（2D）/ `NP_GJK_EPA`（3D） | — |
| 冲量求解 | `[planned]` 仅配置与 `ImpulseN/T` 缓存 | 实现 `SOLVER_SEQUENTIAL_IMPULSE` / `SOLVER_TGS_SOFT` | — |
| 线性积分 / 2D 角度积分 / 逐体 sleep | `[implemented]` | 不重复实现 | — |
| 3D 四元数角速度积分 / 插值 | `[partial]` | `Physics3d.QuatIntegrate` 一阶积分 + 归一化；`PhysicsCore.QuatFixedNlerp` 最短弧 nlerp（`tests/PhysicsCore.test.wang` 16/16 双端）；真 slerp `[planned]` |
| Mesh 几何 | 只登记 `MeshRef3` 句柄 | 从句柄取几何做碰撞 | asset / scene 拥有原始数据 |
| 渲染侧 accumulator + alpha | `[implemented]` `RenderAdvanceSeconds` | 用 `Interpolate` 画插值帧 | render 车道绘制 |
| 网络传输 | loopback `[implemented]`；`[planned]` 本地双实例 / socket | 业务只依赖 tick、输入序列、frame_hash | NetSync 车道接传输 |
| Editor step / 回滚 / 画 Image | `[implemented]` `Step/Restore/EditorDraw` | 面板接线 | editor 车道做 UI / 截图 |

## 3. 公开 API（PascalCase）

### 3.1 Q 与 id

`QOne() = 1_000_000`、`QOneSquared()`。位置：Q 单位；速度：Q 单位/tick；重力与加速度：Q 单位/tick²；质量/惯性：Q 单位，倒数 `InvMass = Q² / Mass`，加速度 `= Force * InvMass / Q`。范围在 `BodyValidate` / `WorldValidate` 中显式拒绝。

`BodyTypeStatic/Kinematic/Dynamic()`、`Dim2/Dim3()`、`MaxContactPoints()`；
形状 `ShapeKindCircle/Box/Polygon/Capsule/Sphere/Convex/Mesh()`；
`BroadphaseNone/BruteForce/SweepPrune()`、`NarrowphaseNone/Sat/GjkEpa()`、`SolverNone/SequentialImpulse/TgsSoft()`；
`CombineAverage/Min/Max/Multiply()`、`EventSleep/EventWake()`、`TickSecondsQ()`、`TicksPerSecond()`；
`TransportLoopback/LocalDual/Socket()`。
if 链名称解析：`BroadphaseId/NarrowphaseId/SolverIdOf/TransportId(name)`，未知返回 `-1`；反向 `...Name(id)`，未知返回 `""`。

### 3.2 刚体与插值

`Rot2 { Angle }`（Q 弧度，按 `2πQ` 整数归一）；`QuatFixed { X,Y,Z,W }`（Q 定点四元数，`|q|² ≈ Q²`）。
`QuatFixedNormalize(q)`（整数 isqrt 归一化，零向量显式退化为 identity）、`QuatFixedNlerp(a, b, alphaQ)`（最短弧，点积为负时翻转 b，端点 0/Q 保持逐位原值）。
`RigidBody` 显式字段：`Id, BodyType, Dim, Mass, InvMass, Inertia, InvInertia`；2D `Position2X/Y, Angle, Velocity2X/Y, AngularVelocity2, Force2X/Y, Torque2`；3D `Position3X/Y/Z, Rotation3, Velocity3X/Y/Z, AngularVelocity3X/Y/Z, Force3X/Y/Z, Torque3X/Y/Z`；共享 `Sleeping, SleepTimer, Ccd, ShapeId, MaterialId`（后两者 `-1` 表示未绑定）。
函数：`BodyNew/BodySetMass/BodyValidate/BodyClone/BodyHash`、`Interpolate(a, b, alphaQ)`（整数 lerp，供渲染在两快照间插值；位置/速度线性，`Rotation3` 走最短弧 `QuatFixedNlerp` 并归一化，修复中点非单位四元数与反向端点对消）。

### 3.3 形状

2D：`Circle2 { Id, Radius }`、`Box2 { Id, HalfW, HalfH }`、`Polygon2 { Id, Vertices: List<Point2Q> }`、`Capsule2 { Id, Radius, HalfHeight }`；
3D：`Sphere3 { Id, Radius }`、`Box3 { Id, HalfX, HalfY, HalfZ }`、`Capsule3 { Id, Radius, HalfHeight }`、`Convex3 { Id, Vertices: List<Point3Q>, Faces: List<int64> }`（三角面索引）、`MeshRef3 { Id, MeshHandle, VertexCount, Label }`（**只登记引用**）。
构造器 `XxxNew(...)` 在 id / 尺寸 / 顶点数 / 面索引越界时返回 `Ok=false, Error=...`。

### 3.4 材料与接触

`Material { Ok, Error, Id, Friction, Restitution, FrictionCombine, RestitutionCombine }`；`MaterialNew(id, frictionQ, restitutionQ)` 把 `[0,Q]` 钳位；`MaterialValidate` 拒绝手工越界；`MaterialCombine(a,b) -> OpResultPair` 按 A 的模式计算 average / min / max / multiply（全整数）。

`ContactPoint { FeatureId, Penetration, PX/PY/PZ, NX/NY/NZ, ImpulseN, ImpulseT }`（法线长度 Q；`ImpulseN/T` 是 warm-start 缓存）；`Manifold { Ok, Error, IdA, IdB, Dim, NX/NY/NZ, Depth, FeatureKey, MaterialId, Points }`。
函数：`ContactPointNew/Validate/Clone/Less/Sort`、`ManifoldNew/SetNormal/Add/Normalize/Clone/SortKey/Less/Sort/Validate/Hash`、`FeatureKeyOf`。
稳定插入排序；`ManifoldNormalize` 保证 `IdA <= IdB`、法线 A→B、接触点按 `(FeatureId, Penetration, 坐标)` 字典序；同键保序；最多 4 点，第五个显式拒绝。

### 3.5 世界与 Step

`PhysicsWorld` 含 `Ok, Error, GravityX/Y/Z, FixedDtTicks, SolverIterations, WarmStarting, SleepLinear, SleepAngular, SleepTicks, BroadphaseId, NarrowphaseId, SolverId, MaxTicksPerStep, Tick, EventSeq, Bodies, Manifolds, Inputs, Events, Scratch`。
`WorldNew(gravityX, gravityY, gravityZ, dtTicks, iterations)`、`WorldValidate`、`WorldSetCollision`、`FrameHash/StateHash`。
**`Step(world, dt_ticks) -> OpResult`**：唯一时间源，`dt_ticks` 必须是 `FixedDtTicks` 的整数倍且 `<= MaxTicksPerStep`。每个子 tick 顺序固定：应用输入 → broadphase → narrowphase → solve → integrate → sleep，`Tick += FixedDtTicks`。阶段 id 无法解析返回 `physics: <stage> id not available in this build`，`Stats.Rejected += 1`，不静默降级。统计在 `StepScratch.Stats` 中，每次 `Step` 重置，故可逐 tick 对照。

### 3.6 帧同步 / 状态同步 / 单机

- 输入：`InputCmd { Sequence, Tick, BodyId, Fx, Fy, Fz, Torque, Applied }`，`InputNew/Clone/Less/Sort`、`InputEnqueue(w, cmd)` 按 `(Tick, BodyId, Sequence)` 稳定插入；`Step` 只消费 `Tick <= 世界Tick` 且未应用的输入。
- 事件：`PhysicsEvent { Sequence, Tick, BodyA, BodyB, Kind }`，`EventNew/Clone/Less/Sort`；sleep/wake 由 `Step` 产生，插入时稳定排序并计入 `FrameHash`。
- 帧同步：`ReplayHash(seed, trace, ticks)` 克隆种子世界、重放有序输入、返回 `FrameHash`；同种子 + 同 trace 双跑逐位相同。**单机 = 空 trace 的帧同步特例**。
- 状态同步：`Snapshot { Tick, Bodies, EventHash }`，`SnapshotNew/SnapshotHash/SnapshotText(s, digits)/Restore(w, snap)`；`Interpolate` 在两快照间按 Q alpha 插值（供渲染；四元数 slerp 为 `[planned]`）。
- 传输：`NetFrame { Tick, InputHash, FrameHash }`、`NetFrameNew/Hash/Less/Sort`、`InputTraceHash(trace)`、`SyncReport`、`NetSyncCheck/DualInstanceCheck`、`NetSyncConfig`，`TransportSend(cfg, frame)` 以 if 链分派。loopback `[implemented]`；本地双实例 / socket `[planned]` 且显式报错，不静默回退。

### 3.7 渲染解耦与 Editor

`RenderClock { AccQ, MaxTicks }`、`RenderClockNew(maxTicks)`、`RenderPlan { TicksToStep, Alpha }`、`RenderAdvanceSeconds(clock, dtSecondsQ)`：渲染帧时间用 Q 秒整数累成 tick 数与 alpha；渲染侧调 `Step(w, TicksToStep)`，再用 `Interpolate(prev, next, Alpha)` 画帧。**可变 dt 不进入 `Step`**，API 名 `dt_ticks` vs `dt_seconds` 不隐式转换。

`EditorDraw(w, img: image.Image) -> DrawStats { Width, Height, Bodies, NonBlack, FrameHash }`：不启动游戏即可 step / `Restore` 回滚 / 画到 `image.Image`；`FrameHash` 来自 `image.frame_hash(img)`，非程序人员用 PNG + 哈希做视觉验收。

## 4. 2D / 3D 车道接入

2D：

```wang
let w = phys.WorldNew(0, -20000000, 0, 1, 8);
let b = phys.BodyNew(id, phys.BodyTypeDynamic(), phys.Dim2());
phys.BodySetMass(b, 2000000, 4000000);
b.Position2X = xQ; b.Position2Y = yQ; b.ShapeId = circle.Id; b.MaterialId = mat.Id;
w.Bodies.Push(b);
phys.Step(w, 1);   // 固定 tick；渲染另用 RenderAdvanceSeconds + Interpolate
```

2D 接触法线 `(nx, ny, 0)`，`Dim2()`，形状用 `Circle2/Box2/Polygon2/Capsule2`。narrowphase 挂 `NP_SAT` 分支：生成 `ContactPoint`，`ManifoldSetNormal` 设法线/深度，`ManifoldAdd` 自动稳定排序并重算 `FeatureKey`。

3D：

```wang
let w = phys.WorldNew(0, -9810000, 0, 1, 10);
phys.WorldSetCollision(w, phys.BroadphaseSweepPrune(), phys.NarrowphaseGjkEpa(),
    phys.SolverSequentialImpulse());
let b = phys.BodyNew(id, phys.BodyTypeDynamic(), phys.Dim3());
b.Position3X = xQ; b.Position3Y = yQ; b.Position3Z = zQ;
b.Rotation3 = phys.QuatFixedNew(0, 0, 0, phys.QOne());
```

3D 形状用 `Sphere3/Box3/Capsule3/Convex3/MeshRef3`；Mesh 只登记资产句柄。四元数角速度积分 `[planned]`，当前 `Rotation3` 保持调用方写入值。

solver 车道：从 `ContactPoint.ImpulseN/ImpulseT` 读 warm-start，按 `SolverIterations` 迭代后写回；`WarmStarting=false` 时每步清零。骨架目前只存不写。

## 5. 未做项（不写成已支持）

- `[planned]` 具体 narrowphase：无 SAT / GJK-EPA 接触生成；`Contacts` 只统计调用方提供的流形数。
- `[planned]` 具体 solver：无冲量求解；`Solved = manifolds × iterations` 是配置记账，`ImpulseN/T` 不被写入。
- `[planned]` `BP_SWEEP_PRUNE` 空间索引实现：四叉/八叉/SAP/BVH 由单独车道挂分支；当前该 id 显式报错，暴力基线 `[implemented]`。
- `[planned]` CCD 连续碰撞 / TOI；`Ccd` 只是标志位。
- `[planned]` 3D 四元数角速度积分与 slerp；约束/关节；island 休眠传播（当前逐体阈值）；多线程分区求解。
- `[planned]` 形状/材料注册表、序列化到编辑器资产、NetSync 真实 socket 与双实例编辑器联机 UI（需截图 + tick/快照一致性命令证据，由对应车道完成）。
- `[blocked]` 原生 FFI / 动态库：无 `extern`，核心不依赖宿主，符合硬约束。
- 本模块尚未进入冻结接口；签名落 `docs/interface-lock.md` 由整合者完成。

## 6. 验证记录（本机实跑）

工具链：`C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe`（新编译器，builtin 全 PascalCase 无别名）。工作目录：仓库根。所有命令用 **pwsh 7**（`pwsh -NoProfile -Command ...`），仅跑本车道两文件，不跑全量套件。

```powershell
$w = "C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
& $w check src\physics\PhysicsCore.wang
& $w check tests\PhysicsCore.test.wang
& $w test tests\PhysicsCore.test.wang -j 2
& $w test tests\PhysicsCore.test.wang -j 2 --native
```

（双端跑完后在本节填：用例数、固定 `FrameHash`、`EditorDraw` 的 `image.frame_hash`、双端一致的原始输出。）

## 6. 最终验收（2026-12-12）

- `wang check src/physics/PhysicsCore.wang` → ok: 3 module(s), 159 function(s), 33 struct(s)
- `wang test tests/PhysicsCore.test.wang -j 1` → 15 passed, 0 failed
- 同上 `--native` → 15 passed, 0 failed, 0 unsupported
- FrameHash 双端一致 `1234919892`；EditorDraw frame_hash 双端一致 `-2040261809886066`
- 修复记录：`Integrate` while 循环补 `i += 1`（此前死循环）；`MAX_BODY_ID` 与 `MAX_ID` 拆分；broadphase 排除 static/static；材质组合使用第二材质的 combine 模式；四元数构造不再钳制越界分量。