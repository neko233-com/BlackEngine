# physics3d — int64 定点 3D 刚体物理

单文件模块：`src/physics/physics3d.wang`。测试：`tests/physics3d.test.wang`。其他仓库文件只读；未执行任何 git 写。

## 权威状态与口径

- **Q20 定点**：`Q = 1048576`。位置、四元数、线/角速度、质量、惯量、接触点/法线/穿深、冲量、摩擦/恢复系数、关节锚点、事件队列全部 `int64`。乘法 `(a*b)/Q`，除法 `(a*Q)/b`，开方 Newton 整数迭代；**模拟路径无 float64、无浮点取模、无位运算**。测试常量亦为整数（`q(n)=n*Q`，`q100(n)=n*Q/100`）。float64 只允许出现在渲染插值或一次性诊断，本模块内零处。
- **tick 唯一时间源**：`Step(world, dtTicks) -> PhysicsWorld`，`TicksPerSecond() = 60`。不读墙钟、不读随机源；`Step` 为纯函数，输入 world 不被修改（全量克隆后返回新 world）。无顶层 `var`，无 `gc.collect`。
- **确定性**：候选对按 `(idA,idB)` 插入排序，接触按 `(idA,idB,featureId)` 插入排序，事件按注册序去重追加。`FrameHash(world)` 只压入定点权威状态与帧号。同一初始状态 + 同一 tick 序列，解释器与 native AOT 逐位一致（见下表）。
- **帧率解耦**：物理只吃 `dt_ticks`；可变渲染 dt 只进 `RenderClock`/`PlanRenderTicks(dtSecondsQ)`（Q20 秒），产出 `{Ticks, AlphaQ}`；`AdvancePlanned` 按整数 tick 推进物理，`Interpolate` 用 alpha 在相邻快照间插值。无 `dt_seconds` → `Step` 的隐式转换，`Step` 无秒重载。
- **NetSync 一等可选库**：`NetTransport`（`kind/push(tick,frameHash)/frame_hash`）可替换；`LoopbackTransport` 为本机双实例实现；业务只依赖 tick、输入序列、`frame_hash`。编辑器双实例自检 `DualInstanceCheck` 比较两侧 `FrameHash` 与预览像素 hash。
- **网络三态**：帧同步 `ReplayTicks(initial, ticks)` + `SetForce/SetTorque` 录制输入；状态同步 `SnapshotWorld / Rollback / Interpolate(alphaQ)`（快照含接触缓存与事件，回滚后 replay 逐位一致）；单机 = 帧同步特例。
- **Editor 无运行预览**：`PreviewDraw(world, image, pixelsPerUnitQ, ox, oy)` 直接画到 `image.Image`（不启动游戏、不依赖窗口），`PreviewHash(img)` 取 `image.frame_hash`。

## 公开 API（PascalCase）

- 形状：`ShapeSphere/ShapeBox/ShapeCapsule/ShapeConvexHull/ShapeMesh`，`ValidateHull`。
- 刚体：`RigidBody3D`、`BodyNew`、`CloneBody`；`Static|Kinematic|Dynamic`，对角逆惯量近似，休眠，CCD 开关。
- 四元数：`QuatIdentity/Normalize/Conjugate/Mul/Rotate/Integrate`（`Vec4Q`，一阶积分 + 整数归一化，无三角函数）。
- 世界：`PhysicsWorld/WorldNew/WorldAddBody/WorldAddJoint/Step/ValidateWorld/Narrowphase/Raycast/CcdSubstepsDefault/EventKey/EventA/EventB/FrameHash/WorldHash/i_text`。
- 关节：`JointBallSocket/JointHinge/JointFixed`。
- 网络/预览：`SnapshotWorld/Rollback/Interpolate/ReplayTicks/SetForce/SetTorque/PreviewDraw/PreviewHash/RenderClockNew/PlanRenderTicks/AdvancePlanned/NetTransport/LoopbackTransport/DualInstanceCheck/Q20/TickQ`。

## 实现状态

- `[implemented]` 全部形状、AABB broadphase（稳定排序）、Sphere-Sphere / Sphere-Box / Box-Box **SAT 15 轴** / Capsule-Sphere / Capsule-Box（9 点采样）/ 凸包与静态网格 GJK+EPA / 静态三角 Möller–Trumbore、顺序冲量 + 接触缓存 warm starting（法向）+ 摩擦 + 恢复 + 休眠、Ball/Socket + Hinge + Fixed、整数碰撞事件队列、Raycast（球/盒/胶囊/三角/凸面 hull）、CCD 子步、快照/回滚/插值/tick replay/Editor 预览、非法参数与非凸 hull 显式拒绝。
- `[partial]` GJK+EPA 为**固定 6 探针 + 15 四面体**简化版；Box-Box 流形用重叠 AABB 中心单接触点（无多边形裁剪）；Capsule-Box 为 9 点采样；CCD 为最多 8 子步而非解析 TOI；warm starting 只带法向冲量（摩擦每 tick 重解）。
- `[planned]` 真连续碰撞（TOI/连续体）、软体、布料、破坏、多线程求解器、可插拔八叉树/SAP/BVH broadphase（当前只有 AABB O(n²) 基线）、完整距离 GJK/EPA 多面体扩张、GPU 物理。
- `[blocked]` 真实模型资源：仓库内无 `.obj/.gltf` 物理网格资源与导入管线，且本车道对其他文件只读；当前由调用方传入世界坐标三角列表。

## 数值边界（显式）

- Q20：`1 Q = 1/1048576`。特征容差：hull 平面 `100`（≈1e-4），GJK 体积 `100`、深度 `1`（≈1e-6），SAT 轴长 `100`，ray `det` 容差 `100`。`ISqrt` 最多 64 次 Newton 迭代。
- GJK：6 个支持方向（±分离轴 + 两条垂线），15 个四面体，EPA 只取包围四面体的最小深度面；极端细长/斜向接触的法线与穿深精度下降。探针未覆盖的最优分离方向会漏检（真距离 GJK `[planned]`）。
- Mesh：每三角挤出 `MeshThickness() = 0.02` 的薄凸棱柱参与接触；raycast 用零厚度三角。薄板两侧近距离接触的数值精度受该厚度限制。
- Box-Box：15 轴最小穿深 + 重叠 AABB 中心单接触点；旋转盒接触点非真实裁剪多边形。
- CCD：`CcdSubstepsDefault() = 8`，位移超过 `半径/2` 时按整数商增加子步并封顶；超高速物体仍可能穿透。
- Warm start：法向冲量按 `(AId,BId,FeatureId)` 匹配；摩擦不跨帧继承（否则饱和冲量使 delta 为零，摩擦失效——实测过）。
- 非法 `dtTicks<=0`、动态质量 `<=0`、无效形状、非凸/错误绕序 hull、重复 id、关节引用不存在：`Step` 返回 `Error != ""`、`Frame == 0`、状态不变。

## 双端实测数字（本机 debug，单文件测试；未跑全量）

命令：

```powershell
$w = "C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
& $w check src\physics\physics3d.wang
& $w test tests\physics3d.test.wang -j 4 -v
& $w test tests\physics3d.test.wang -j 4 --native -v
```

| 项 | 解释器 | native AOT |
|---|---|---|
| 用例 | 17 passed / 0 failed | 17 passed / 0 failed / 0 unsupported |
| `frame_hash_vector`（tick 10/20/30/40） | `78642106 325932048 1111552866 518360161` | **逐位相同** |
| 双跑 `frame_hash` | `1449980703 = 1449980703` | 同值 |
| 回滚后 replay | `snap=1508025538 restored=1508025538`，`full=1136059925 replayed=1136059925` | 同值 |
| 自由落体 65 tick | `y=244mm`, `vy=5mm/s` | 同值 |
| 弹跳（e=0.8） | `bounced=true peak=244mm` | 同值 |
| 堆叠 90 tick | `lower=497mm upper=1492mm contacts=2` | 同值 |
| 摩擦 50 tick | `vx=380mm/s`（初速 2000mm/s） | 同值 |
| CCD 10 tick | `z_ccd=2577mm`, `z_naive=33332mm` | 同值 |
| GJK 重叠/分离 | `overlapping=1 separated=0 pen=489mm nxQ=428079` | 同值 |
| raycast | `Sphere@4000 Box@4500 Capsule@4700 Mesh@2000` | 同值 |
| Editor 预览 | `image_hash=3435643024195627 world_hash=1996170416` | 同值 |
| 显式拒绝 | hull / dt / mass 三条错误串均非空，`Frame=0` | 同值 |
| 渲染节拍（120Hz 显示 / 60Hz 物理） | `first_ticks=0 alpha=524288 second_ticks=1 alpha=0 tickQ=17476` | 同值 |
| 双实例自检 | `match=true hashA=663291099 hashB=663291099 previewA=7154219812616714 previewB=7154219812616714` | 同值 |
| 可替换 transport | `kind=loopback tick=20 hash=663291099` | 同值 |

解读：`z_naive=33332mm` 表示无 CCD 时 200 m/s 小球直接穿过 0.1m 薄墙；`z_ccd=2577mm` 表示 8 子步把它挡在墙前（墙近面 2900mm）。

## 车道边界

本车道只新建上述三个文件。`physics_core` / `spatial_index` 在本仓库中不存在（只读检索确认），故 broadphase 自带 AABB 基线；接口冻结文件 `docs/interface-lock.md` 未改（本模块为新增 API，未修改任何既有签名）。