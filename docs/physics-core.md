# 物理共享核心 physics_core — 设计与车道边界

状态标签遵循 `docs/interface-lock.md`：`[implemented]` 需本机命令佐证，`[partial]` 写明限制，`[planned]` 仅设计，`[blocked]` 写明缺失能力。

## 1. 定位与交付

本模块是 2D / 3D 物理车道**共享的数据与调度骨架**，不是完整物理引擎。对标 2026 年现代引擎的四件事在此落地为数据结构与接口：

1. 确定性固定步长（fixed dt + accumulator + 纯 `(state, dt)` 推进）；
2. 显式接触流形（每个接触点、法线、穿透深度、FeatureId、稳定排序、warm-start 缓存字段）；
3. 材料（friction / restitution 定点 int64，可配置组合规则）；
4. Solver 配置（迭代次数、warm starting、sleep 阈值、broadphase / narrowphase / solver 可插拔 id）。

交付文件（仅此三个；其他文件只读、未执行任何 git 写操作）：

- `src/physics/physics_core.wang` — 共享核心；公开符号全部 PascalCase。
- `tests/physics_core.test.wang` — 13 个用例，解释器 + native AOT 双端。
- `docs/physics-core.md` — 本文件。

**接口冻结状态**：本模块尚未写入 `docs/interface-lock.md`（本车道无权改该文件）。整合者合并时需在冻结契约中新增一节，签名以本文件第 3 节为准；在此之前，下游车道按本文件引用，不要假定已有冻结编号。

## 2. 共享边界（谁拥有什么）

| 领域 | 本模块 | 2D / 3D 碰撞车道 | 其他车道 |
|---|---|---|---|
| RigidBody 字段、材料、接触点/流形结构 | 拥有 | 只读 / 填充 | 只读 |
| 固定步长调度顺序与计数器 | 拥有 | 在 if 链分支里挂实现 | 只读 |
| broadphase 配对生成 | `[planned]` 仅 id 与 if 链 | 实现 `BP_BRUTE_FORCE` / `BP_SWEEP_PRUNE` 分支 | — |
| narrowphase 碰撞检测 | `[planned]` 仅 id 与 if 链 | 实现 `NP_SAT`（2D）/ `NP_GJK_EPA`（3D）分支 | — |
| 冲量求解 | `[planned]` 仅 id、迭代数与 warm-start 缓存字段 | 实现 `SOLVER_SEQUENTIAL_IMPULSE` / `SOLVER_TGS_SOFT` 分支 | — |
| 线性积分 / 2D 角度积分 / sleep | `[implemented]` | 不重复实现 | — |
| 3D 四元数角速度积分 | `[planned]` | 可按需补 | — |
| 具体几何（Mesh 顶点等） | 只登记 `MeshRef3` 句柄 | 拥有几何解析 | asset / scene 车道拥有原始数据 |

硬约束：无顶层 `var`、无墙钟、无随机源、无函数指针、无位运算；每帧对象由调用方持有（bodies / manifolds / scratch 三个列表 + scratch 内的 `List<int64>` 配对缓冲），调度器内不新建大对象。

## 3. 公开 API（PascalCase）

### 3.1 常量与 id（通过函数暴露，因为顶层 `let` 是模块私有）

`FixedOne()`、`BodyTypeStatic/Kinematic/Dynamic()`、`Dim2/Dim3()`、`MaxContactPoints()`；
形状 `ShapeKindCircle/Box/Polygon/Capsule/Sphere/Convex/Mesh()`；
`BroadphaseNone/BruteForce/SweepPrune()`、`NarrowphaseNone/Sat/GjkEpa()`、`SolverNone/SequentialImpulse/TgsSoft()`；
`CombineAverage/Min/Max/Multiply()`。
名称到 id 的 if 链：`BroadphaseId(name)`、`NarrowphaseId(name)`、`SolverIdOf(name)`，未知名返回 `-1`；反向 `BroadphaseName(id)`、`NarrowphaseName(id)`、`SolverName(id)`，未知 id 返回 `""`。

### 3.2 刚体

`Rot2 { Angle }`（弧度，积分后归一到 `[0, 2π)`）；`QuatFixed { X, Y, Z, W }`（1e6 定点，`|q|² ≈ 1e12`）；`QuatFixedIdentity/New/FromVec4/ToVec4/Validate`。

`RigidBody` 显式字段：`Id, BodyType, Dim, Mass, InvMass, Inertia, InvInertia`；
2D：`Position2, Rotation2, Velocity2, AngularVelocity2, Force2, Torque2`；
3D：`Position3, Rotation3, Velocity3, AngularVelocity3, Force3, Torque3`；
共享：`Sleeping, SleepTimer, Ccd, ShapeId, MaterialId`（后两者为可插拔引用 id，`-1` 表示未绑定）。
函数：`BodyNew(id, bodyType, dim)`、`BodySetMass(b, mass, inertia) -> OpResult`、`BodyValidate(b) -> string`、`BodyHash(b) -> int64`。

### 3.3 形状（全部显式结构，构造失败时 `Ok=false, Error=...`）

2D：`Circle2 { Id, Radius }`、`Box2 { Id, HalfW, HalfH }`、`Polygon2 { Id, Vertices: List<Vec2> }`、`Capsule2 { Id, Radius, HalfHeight }`；
3D：`Sphere3 { Id, Radius }`、`Box3 { Id, HalfX, HalfY, HalfZ }`、`Capsule3 { Id, Radius, HalfHeight }`、`Convex3 { Id, Vertices: List<Vec3>, Faces: List<int64> }`（面为三角索引三元组）、`MeshRef3 { Id, MeshHandle, VertexCount, Label }`（**只登记引用，不存顶点**）。
对应构造函数统一为 `XxxNew(...)`；非法 id / 非正尺寸 / 顶点数越界 / 面索引越界均在构造时拒绝。

### 3.4 材料

`Material { Ok, Error, Id, Friction, Restitution, FrictionCombine, RestitutionCombine }`，`MaterialNew(id, friction, restitution)` 把 `[0,1]` 浮点转为 1e6 定点（越界钳到端点，NaN 归零）；`MaterialValidate` 拒绝手工写入的越界字段；`MaterialCombine(a, b) -> OpResultPair` 按 A 的组合模式逐项计算（average / min / max / multiply，乘法的定点除法为整数除法）。

### 3.5 接触与流形

`ContactPoint { FeatureId, Penetration, PX/PY/PZ, NX/NY/NZ, ImpulseN, ImpulseT }` — 后两项是 warm-start 缓存字段（本骨架只存不写）。
`Manifold { Ok, Error, IdA, IdB, Dim, NX/NY/NZ, Depth, FeatureKey, MaterialId, Points }`。
函数：`ContactPointNew/Validate/Less/Sort`、`ManifoldNew/SetNormal/Add/Normalize/SortKey/Less/Sort/Validate/Hash`、`FeatureKeyOf(points)`。
稳定排序用原地插入排序；`ManifoldNormalize` 保证 `IdA <= IdB`、法线朝 A→B、接触点按 `(FeatureId, Penetration, 坐标)` 字典序排列，同键保序；最多 `MaxContactPoints() = 4` 个点，第五个显式拒绝。

### 3.6 世界与调度

`PhysicsWorld { Ok, Error, GravityX/Y/Z, FixedDt, SolverIterations, WarmStarting, SleepLinear, SleepAngular, SleepSeconds, BroadphaseId, NarrowphaseId, SolverId, MaxSubSteps, Accumulator, Frame }`；
`WorldNew(gravity, dt, iterations)`、`WorldValidate`、`WorldSetCollision`、`WorldHash`。
`StepStats { Steps, BroadphaseCalls, NarrowphaseCalls, SolveCalls, IntegrateCalls, Integrated, SleepCalls, Pairs, Contacts, Solved, SleepTransitions, Rejected }`；
`StepScratch { Stats, PairBuffer }`，`StepScratchNew/Reset`。
`WorldStep(w, bodies, manifolds, scratch) -> OpResult` 推进**一个**固定步；`WorldTick(w, bodies, manifolds, scratch, frameDt) -> OpResult` 把可变帧时间折算为固定子步（`Accumulator` 存在 world 里，`MaxSubSteps` 截断后按整数减法丢弃余量）；`StateHash(w, bodies, manifolds) -> int64` 汇总双跑一致性校验。

调度顺序固定：**配置/输入校验 → broadphase → narrowphase → solve → integrate → sleep**。任一阶段 id 无法解析返回 `OpResult { Ok=false, Error="physics: <stage> id not available in this build" }` 并且 `Stats.Rejected += 1`，不静默降级。阶段函数按 id 的 `if` 链分派，新增实现只需加分支，不用函数指针（Wang 无函数指针 / trait / enum）。

## 4. 确定性契约

- 所有积分只读 `w.FixedDt` 与传入 state，不读 `Time.*` / `Random.*`，不读写模块级可变对象；顶层常量为 `let` 标量。
- 材料、3D 旋转、哈希折叠用 int64 1e6 定点；哈希为 `(h * 16777619 + v) % 2147483647`，浮点先乘 1000 再转 int64，规避 AOT 浮点求模不支持（已实测：`AOT does not support float modulo`，已从 `WorldTick` 余量逻辑移除）。
- 浮点积分顺序写死：先加速度、再速度、再位置，2D 角度按常量 `2π` 归一；无随机顺序、无 map 遍历顺序参与。
- 双跑判据：同输入两次 `WorldStep` 序列后 `StateHash` 逐位相等；用例 `double_run_is_bit_identical` 覆盖。
- 非法参数在所有构造器和 `WorldStep` 入口显式拒绝；错误信息是接口的一部分，改文案需同步本文件与测试。

## 5. 2D / 3D 车道接入方式

2D 车道：

```wang
import "../physics/physics_core.wang" as phys;
let w = phys.WorldNew(bmath.v3(0.0, -20.0, 0.0), 1.0 / 60.0, 8);
let b = phys.BodyNew(id, phys.BodyTypeDynamic(), phys.Dim2());
phys.BodySetMass(b, mass, inertia);
b.Position2.x = x; b.Position2.y = y; b.ShapeId = circle.Id; b.MaterialId = mat.Id;
phys.WorldStep(w, bodies, manifolds, scratch);   // 用同一 scratch 跨帧复用
```

2D 接触的法线用 `(nx, ny, 0)`，`Dim = Dim2()`；形状用 `Circle2 / Box2 / Polygon2 / Capsule2`。narrowphase 挂在 `NP_SAT` 分支：生成 `ContactPoint`，调用 `ManifoldAdd`（内部自动稳定排序与重算 `FeatureKey`），法线/深度走 `ManifoldSetNormal`。

3D 车道：

```wang
let w = phys.WorldNew(bmath.v3(0.0, -9.81, 0.0), 1.0 / 60.0, 10);
phys.WorldSetCollision(w, phys.BroadphaseSweepPrune(),
    phys.NarrowphaseGjkEpa(), phys.SolverSequentialImpulse());
let b = phys.BodyNew(id, phys.BodyTypeDynamic(), phys.Dim3());
phys.BodySetMass(b, mass, inertia);
b.Position3 = bmath.v3(x, y, z);
b.Rotation3 = phys.QuatFixedFromVec4(bmath.v4(0.0, 0.0, 0.0, 1.0));
```

3D 形状用 `Sphere3 / Box3 / Capsule3 / Convex3 / MeshRef3`。Mesh 只登记资产句柄，顶点数据仍在 asset / scene 车道；碰撞车道按需从句柄取几何，核心不缓存。四元数角速度积分 `[planned]`：当前 `Integrate` 只更新 3D 线速度/位置，`Rotation3` 保持调用方写入的值；若车道需要转向，先在自身模块实现积分并写回 `Rotation3`。

solver 车道：从 `ContactPoint.ImpulseN / ImpulseT` 读 warm-start 值，按 `w.SolverIterations` 迭代后写回；`w.WarmStarting=false` 时每步清零。当前骨架不写这两个字段（见未做项）。

## 6. 未做项（不写成已支持）

- `[planned]` 具体 broadphase 配对生成：`BP_BRUTE_FORCE` / `BP_SWEEP_PRUNE` 只计阶段调用数，`Pairs` 恒 0，`PairBuffer` 恒空。
- `[planned]` 具体 narrowphase：无 SAT / GJK-EPA 接触生成；`Contacts` 只统计调用方已提供的流形数，不生成新接触。
- `[planned]` 具体 solver：无冲量求解；`Solved = manifolds × iterations` 只是配置记账，`ImpulseN / ImpulseT` 不被写入，warm starting 仅预留字段。
- `[planned]` CCD 连续检测：`Ccd` 只是标志位，无扫掠/时间-of-impact 实现。
- `[planned]` 3D 四元数角速度积分与 slerp；当前用 `QuatFixedFromVec4` 显式写入。
- `[planned]` 形状注册表与材料注册表（列表查询 / id 回收 / 跨世界共享）；当前只有 id 字段。
- `[planned]` 约束与关节、island / 接触图休眠传播（当前 sleep 是逐 body 阈值判定）、多线程分区求解、序列化 / 编辑器检查器接入。
- `[blocked]` 原生 FFI / 动态库加载：无 `extern`，核心不依赖宿主，符合仓库硬约束。
- 本模块**不**属于已冻结接口；签名最终落 `docs/interface-lock.md` 由整合者完成。

## 7. 验证记录（本机实跑）

工具链：`C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe`（新编译器，builtin 全 PascalCase 无别名）。工作目录：仓库根。

```powershell
$w = "C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
& $w check src\physics\physics_core.wang
& $w test tests\physics_core.test.wang -j 4
& $w test tests\physics_core.test.wang -j 4 --native
```

（下列输出在双端跑完后填入；只跑本车道两文件，不跑全量套件。）
