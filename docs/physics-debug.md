# Physics Debug（定点物理调试 / 回放 / NetSync / 无运行预览）

模块：`src/physics/physics_debug.wang`
测试：`tests/physics_debug.test.wang`
产物：`build/shots/physics-debug.png`

公开 API 全部 PascalCase。本车道**不依赖**并行 `physics2d` / `physics3d` 的具体签名：
输入统一抽象为 `*Snapshot`，由整合者从真实物理世界导出。

## 0. 硬规范落实

| 规范 | 落实方式 |
|---|---|
| 定点优先 | 位置/速度/尺寸/角度/接触/流形/统计全部 `int64` **Q16.16**（`FixedScaleOf() = 65536`）。`float64` 只在 Component prop bag 边界出现一次并立即转成定点；不参与模拟决策。 |
| tick 唯一时间源 | `Step(world, dt_ticks)` 是唯一推进入口；不读墙钟、不读随机源。同初始状态 + 同 tick 序列 = 同像素/同 `frame_hash`。 |
| 帧率解耦 | 物理只吃固定 `dt_ticks`。渲染循环自己维护 accumulator，`alpha` 喂给 `WorldSampleInto` / `WorldDrawInterp` 在相邻快照间插值。**可变帧 dt（秒）绝不进入 Step**。 |
| 按语义选 dt | API 名区分 `dt_ticks`（Step）与 `alpha`（渲染插值，Q16.16）；没有隐式秒→tick 转换。动画/UI/Tween 的可变 dt 与本模块无关。 |
| 帧同步 / 状态同步 / 单机 | `WorldRecord` + `Step` = 输入重放；`Rollback` + `SnapshotCompare` = 状态快照对账；alpha 插值 = 状态同步渲染；单机 = dt=1 的回放特例。 |
| NetSync 一等可选库 | 业务只依赖 tick、输入序列、`WorldHash`；传输层（loopback / 本机双实例 / 真实 socket）由整合者替换，不需要改模拟代码。 |
| 稳定排序 | body/shape/contact/manifold/ray 按 `(id, kind, tick, 坐标)` 稳定插入；事件按 `(tick, id, kind)` 插入；diff 按下标逐字段定点比较。 |
| 可插拔 broadphase | 本模块不实现 broadphase；只消费排好序的候选/接触快照，可与暴力基线对照同一 hash。 |
| Editor 无运行预览 | **不启动游戏**也能 `WorldRecord → Step/Rollback → WorldDraw(Interp) → PNG + frame_hash`。这是非程序人员肉眼验收手段。 |
| 0 GC 口径 | 无顶层 `var`；无全局可变对象；无 `gc.collect`。`DebugScratch` / `PhysicsDebugStats` / `RenderSample` 由调用方复用，绘制阶段零大分配。 |

## 1. 入口（编辑器可直接照抄）

```Wang
let world = pdbg.WorldNew(240);            // 只记录最近 240 帧
pdbg.WorldRecord(world, fixedScene);        // 从物理世界导出 Q16.16 快照
pdbg.Step(world, 1);                        // 唯一时间源：推进 1 tick
pdbg.Rollback(world, 0);                    // 回滚任意 tick

let img = image.image_new(96, 72);
let stats = pdbg.StatsNew();
pdbg.WorldDraw(world, img,
    pdbg.ViewNew(pdbg.FixedFromUnits(-4), pdbg.FixedFromUnits(-3),
                 pdbg.FixedFromUnits(4), pdbg.FixedFromUnits(3)),
    pdbg.Cam3DNew(800, 80),
    pdbg.ScratchNew(16), stats);
pdbg.PhysicsDebugSavePng(img, "build/shots/physics-debug.png");
let h = image.frame_hash(img);              // 双端一致的可复制验收数字
```

渲染循环（60/120/144/240 Hz、可变刷新率、VSync）应改用插值入口：

```Wang
let sample = pdbg.RenderSampleNew();        // 复用，不在每帧新建
// accumulator += dt_seconds; while accumulator >= fixed_tick { Step(world, 1); accumulator -= fixed_tick; }
let alpha = pdbg.FixedFromF64(accumulator / fixed_tick); // Q16.16, 自动 clamp 0..1
pdbg.WorldDrawInterp(world, img, alpha, view, cam3d, scratch, stats, sample);
```

`WorldSampleInto` / `WorldDrawInterp` 只写调用方持有的 `RenderSample`，**不改 tick /
cursor**，也不把可变 dt 喂进物理。`WorldDraw` 画出左半幅 2D 俯视 + 右半幅简化 3D
线框；投影全整数（固定系数正交投影，无 `Math.Sin/Cos/Sqrt`），按半幅区域裁剪。

颜色编码（优先级 trigger > sleep > kinematic > static > dynamic）：

| 状态 | RGB |
|---|---|
| static | 48,96,208 |
| dynamic | 64,216,128 |
| kinematic | 72,216,224 |
| sleeping | 96,112,132 |
| trigger | 224,80,224 |
| contact | 255,220,64 |
| manifold | 255,152,48 |
| ray hit / miss | 240,72,72 / 128,56,56 |
| background | 12,14,20 |

## 2. 快照与定点约定

- `BodySnapshot{id,x,y,z,vx,vy,vz,angle, flags}`：坐标/速度 Q16.16；`angle` 为 Q16.16 度。
- `ShapeSnapshot{body,kind,x,y,z,r,hw,hh,depth,angle}`：kind 通过
  `ShapeKindCircle()` / `ShapeKindBox()` / `ShapeKindCapsule()` 取（native AOT 不能通过
  别名解析模块级 `let`）。
- `ContactSnapshot`、`ManifoldSnapshot`、`RaySnapshot`：全部 int64 定点，`tick` 参与稳定排序。
- 转换：`FixedFromUnits` / `FixedToUnits` / `FixedFromF64` / `FixedScaleOf`。
- Animator 输出是 1/1000 定点，`AnimatorBridgeSample` 一次换算成 Q16.16 写入
  `KinematicTarget`；动画模块只读。

## 3. 回放 / 回滚 / 快照对比 / NetSync 校验

- `WorldRecord(w, sc)`：深拷贝 Q16.16 帧，标记 `w.cursor`；超过 `max_frames` 丢最老帧并记 `rejected`。
- `Step(w, dt_ticks)`：`dt_ticks > 0` 才推进 cursor；取 `tick <= cursor` 的最后一帧为 current。
- `Rollback(w, to_tick)`：跳到 `tick <= to_tick` 的最后一帧，供状态同步对账与逐 tick 观察。
- `SnapshotCompare(a,b)` / `DiffText` / `DiffEqualZero`：逐字段定点比较，输出确定性差异。
- `WorldEventAdd` / `WorldEventsText`：事件稳定排序，双跑逐字节一致。
- `WorldHash(w)`：tick、cursor、全部定点快照与事件的确定性 FNV。**这是 NetSync 对账数字**：
  两台本机 editor 实例跑同一输入序列，比较 `WorldHash` 与 PNG `frame_hash` 即可证明一致。
- `WorldText(w)`：`tick / cursor / frames / events / bodies / rejected` 一行摘要。

## 4. Stats

`PhysicsDebugStats`：`tick`、`bodies`、`shapes`、`contacts`、`manifolds`、`pairs`、
`solver_steps`、`raycasts`、`drawn`、`rejected`，全部 int64。`WorldDraw` / `WorldDrawInterp`
把 `stats.tick` 设为回放世界的 tick；`StatsText` / `StatsEqual` 用于双跑验收。

## 5. Component / Prefab / Animator 接线（“挂上去就能用”）

- `PhysicsComponentBridge`：`BridgeAttach` / `BridgeDetach` / `BridgeBodyOf` / `BridgeEntityOf`
  保存显式 `entity → body` 映射。`BridgeSyncFromRegistry` **只读**调用 `reg_get` /
  `prop_count` / `prop_name` / `prop_f64`，float64 在边界转 Q16.16 写入 `BodyTransform`；
  不 tick、不写回。
- Prefab：`BridgeAttachPrefab` 用 `instance_find` 把模板 local id 解析成实例 live id；
  `BridgeCloneForInstance` 复用同一 body id 映射到另一实例。无全局可变。
- `AnimatorBridgeSample` / `AnimatorBridgeSetCapsule` 把 Animator root 位移与胶囊参数变成
  定点 `KinematicTarget`；真实 kinematic body 写回 **[planned]**。
- 越界与重复映射显式拒绝并累加 `rejected`，不静默降级。

## 6. 验收（已跑，非全量）

```powershell
$w = "C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
& $w check src/physics/physics_debug.wang
& $w check tests/physics_debug.test.wang
& $w test tests/physics_debug.test.wang -j 1
& $w test tests/physics_debug.test.wang -j 1 --native
```

9 个测试覆盖：非黑渲染 + 颜色编码 + hash/PNG；component attach/detach/只读定点 sync；
prefab 实例复用；animator root -> Q16.16；双跑 frame hash / stats / PNG 字节一致；
tick 回放 / 回滚 / 快照 diff / 事件排序；**编辑器无游戏逐 tick 预览**；
alpha 插值与固定 tick 解耦 + NetSync hash 双实例一致性；越界拒绝。

最后一条解释器命令打印 `physics-debug netsync: world_hash=... frame_hash=...`；
native 命令打印同样的值。两端 hash 相同即满足“解释器/native 双端一致的 frame_hash”。
PNG 可直接给非程序人员肉眼验收。

**编辑器双实例自检**（NetSync 验收方式，非可选）：同一台电脑开两个 editor 实例，
用 loopback 传输跑同一输入序列；两侧各导出 `WorldHash` 与 `build/shots/physics-debug.png`，
用命令比较数值与截图。真实 socket 传输 **[planned]**，由整合者接线。

## 7. 与并行物理车道的对接（整合者负责）

- 物理车道仍在并行写；本模块不 import 它们、不猜签名。
- 整合者写 adapter：物理 int64 状态 -> `*Snapshot`，把 `solver_steps` 填进 `DebugView`，
  再调用 `WorldRecord` / `Step` / `WorldDraw(Interp)`。
- 新 API **尚未**登记到 `docs/interface-lock.md`（本车道只写这三个文件）；签名冻结由整合者统一登记。
- 编辑器 Gizmo / 渲染器实时叠加、真实 body 写回、真实 socket 传输均为 **[planned]**。