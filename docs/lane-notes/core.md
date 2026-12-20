# CORE lane notes — math layer + scene data layer

本车道交付 BlackEngine 的纯 Wang 数学层与场景数据层，不接触 render / ui / editor / game 代码。
签名以 `docs/interface-lock.md` §4.1 / §4.2 为准；下列条目与冻结签名一一对应。

## 交付文件

- `src/core/Bmath.wang` — Vec2/Vec3/Vec4/Quat/Mat4/Rect 与标量、矩阵函数。
- `src/core/Scene.wang` — Transform/Mesh/Material/Light/Camera/Entity/Scene 与程序化网格。
- `tests/CoreMath.test.wang` — 8 个数学用例。
- `tests/QuatMath.test.wang` — 12 个四元数用例。
- `tests/CoreScene.test.wang` — 5 个场景/网格用例。

## 验证记录（本机实跑）

```powershell
$w = "C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
& $w check src\core\Bmath.wang
# ok: 1 module(s), 29 function(s), 6 struct(s)
& $w check src\core\Scene.wang
# ok: 2 module(s), 43 function(s), 13 struct(s)
& $w test . -j 4
```

`wang test . -j 4` 全绿，本车道 13 个用例全部通过。套件原始汇总行：

```
result: 37 passed, 0 skipped, 0 failed, 37 total
```

`cargo test -p wang-core` 全量通过（lib 17 + language 52 + 其余集成测试），检查器改动无回归。

### 四元数补充验证（本机实跑，VM + native AOT）

```bash
$w check src/core/Bmath.wang
# ok: 1 module(s), 43 function(s), 6 struct(s)
$w test tests/QuatMath.test.wang --quiet
# result: 12 passed, 0 skipped, 0 failed, 12 total
$w test tests/QuatMath.test.wang --native --quiet
# native: 12 passed, 0 failed, 0 unsupported, 1 file(s)
```

既有 `tests/CoreMath.test.wang` 回归：VM 8 passed；native 8 passed, 0 unsupported。

## 数学约定（下游车道必须遵守）

- **Mat4 列主序**：`m` 为 16 元素 `List<float64>`，索引 `col * 4 + row`，col/row 均 ∈ [0, 3]。
- `mat4_mul(a, b)` 返回 `a * b`；向量为列向量，`v' = M v`。
- **右手系**：`v3_cross(a, b)` 为右手叉积；相机在视图空间看向 **-Z**（`mat4_look_at` 等价 gluLookAt）。
- 透视矩阵为 OpenGL 风格：右手系、NDC z ∈ [-1, 1]，`fov_rad` 为垂直全视场角。
- Euler 顺序 Z-Y-X：列向量 `v' = Rz · Ry · Rx · v`；`mat4_trs = T · R · S`。
- 程序化平面在 XZ 平面、y = 0，法线 +Y。
- 三角形绕序为逆时针（CCW），从法线一侧观察；右手系。

## Bmath.wang — 已实现清单

### 结构体

- `Vec2 { x, y }` — 二维向量。
- `Vec3 { x, y, z }` — 三维向量，数学层主力类型。
- `Vec4 { x, y, z, w }` — 齐次向量，矩阵点变换返回类型。
- `Quat { x, y, z, w }` — 四元数，右手系、列向量；运算见下「四元数」清单。
- `Mat4 { m: List<float64> }` — 4×4 列主序矩阵，16 元素。
- `Rect { x, y, w, h }` — 二维矩形，供 UI/碰撞复用。

### 构造与 Vec3 运算

- `v2(x, y)` — 构造 Vec2。
- `v3(x, y, z)` — 构造 Vec3。
- `v4(x, y, z, w)` — 构造 Vec4。
- `v3_add(a, b)` — 分量相加。
- `v3_sub(a, b)` — 分量相减。
- `v3_scale(a, k)` — 标量乘法。
- `v3_mul(a, b)` — 分量逐元素相乘。
- `v3_dot(a, b)` — 点积。
- `v3_cross(a, b)` — 右手叉积。
- `v3_len(a)` — 欧氏长度（`Math.Sqrt`）。
- `v3_norm(a)` — 单位化；零向量返回零向量，不产生 NaN。
- `v3_lerp(a, b, t)` — 线性插值。

### 标量辅助

- `clampf(v, lo, hi)` — 浮点夹取到 [lo, hi]。
- `lerpf(a, b, t)` — 标量线性插值。
- `rad(deg)` — 角度转弧度。

### 矩阵

- `mat4_identity()` — 单位矩阵。
- `mat4_mul(a, b)` — 矩阵积 `a * b`。
- `mat4_translate(t)` — 平移矩阵。
- `mat4_scale(s)` — 缩放矩阵。
- `mat4_rotate_x(a)` — 绕 X 轴旋转（弧度）。
- `mat4_rotate_y(a)` — 绕 Y 轴旋转（弧度）。
- `mat4_rotate_z(a)` — 绕 Z 轴旋转（弧度）。
- `mat4_perspective(fov_rad, aspect, near, far)` — 透视投影，近平面 → NDC -1，远平面 → +1。
- `mat4_ortho(l, r, b, t, n, f)` — 正交投影。
- `mat4_look_at(eye, target, up)` — 视图矩阵，相机看向 -Z。
- `mat4_trs(pos, rot_euler, scale)` — 平移 × 旋转 × 缩放。
- `mat4_point(m, p)` — 点变换，保留 w 供透视除法。
- `mat4_dir(m, p)` — 方向变换（忽略平移列，w = 0）。

### 四元数

- `QuatIdentity()` — 单位四元数 (0, 0, 0, 1)。
- `QuatFromAxisAngle(axis, angle_rad)` — 轴角；内部单位化轴，零轴返回单位四元数。
- `QuatFromEuler(e)` — Euler Z-Y-X，`q = qz · qy · qx`，弧度；与 `mat4_trs` 同一顺序。
- `QuatMul(a, b)` — 四元数积 `a · b`；列向量下 b 先作用于向量，再由 a 作用。
- `QuatConj(q)` — 共轭。
- `QuatLen(q)` — 模长。
- `QuatDot(a, b)` — 点积。
- `QuatNorm(q)` — 单位化；近零（len² < 1e-12）回退单位四元数，不产生 NaN。
- `QuatInverse(q)` — 逆（共轭 / len²）；近零回退单位四元数，与 `QuatNorm` 同一安全规则。
- `QuatRotateVec(q, v)` — 旋转向量；调用方应传入单位四元数。
- `QuatToMat4(q)` — 纯旋转 4×4，列主序，布局对齐 `mat4_rotate_x/y/z`。
- `Mat4ToQuat(m)` — 取矩阵旋转部分；平移列/缩放忽略，输入假定为正交旋转阵。
- `QuatSlerp(a, b, t)` — 最短弧球面插值；t 夹取到 [0, 1]；近平行退化为归一化线性插值；q 与 -q 视为同一朝向，反平行情形解析为 a。

## Scene.wang — 已实现清单

### 结构体

- `Transform { position, rotation, scale: Vec3 }` — 本地变换；rotation 为 Euler 角度。
- `Mesh { positions, normals, uvs: List<float64>; indices: List<int64> }` — 扁平网格：位置/法线每顶点 3 个浮点，UV 每顶点 2 个浮点。
- `Material { albedo, emissive: int64; roughness: float64; alpha: int64 }` — albedo/emissive 为打包 RGB，alpha 0..255。
- `Light { dir: Vec3; color: int64; intensity: float64; casts_shadow: bool }` — 方向光；dir 已单位化。
- `Camera { position, target, up: Vec3; fov_deg, near, far: float64 }` — 相机状态。
- `Entity { id: int64; name: string; transform: Transform; mesh: Mesh; material: Material; visible: bool }` — 扁平实体。
- `Scene { entities: List<Entity>; light: Light; ambient: float64 }` — 场景根。

### 函数

- `transform_default()` — 单位变换：位置原点、旋转零、缩放 (1,1,1)。
- `camera_default()` — 默认相机：(0,0,5) 看向原点，上方向 +Y，fov 60°，near 0.1，far 1000。
- `light_default()` — 默认方向光：方向 (0.5,-1,0.35) 单位化，白色，强度 1.0，投影开启。
- `material_default()` — 默认材质：白色漫反射、自发光 0、粗糙度 0.8、不透明。
- `mat_solid(color)` — 纯色材质：albedo = color，其余默认。
- `mesh_cube()` — 单位立方体，中心原点，边长 1；24 顶点（每面 4 顶点），36 索引。
- `mesh_plane(subdiv)` — XZ 平面；`subdiv` 为每边分段数，<1 钳到 1；顶点 `(subdiv+1)²`，索引 `2·subdiv²·3`。
- `mesh_pyramid()` — 四棱锥：底面 y=-0.5、边长 1， apex (0,0.5,0)；6 三角形，18 索引。
- `entity_new(id, name, mesh, material)` — 新建实体，变换默认、可见。
- `scene_new()` — 空场景，默认光与环境光 0.2。
- `scene_add(scene, e)` — 追加实体。

## 测试覆盖

- 矩阵乘法结合顺序：`T·S` 与 `S·T` 结果不同，验证 `mat4_mul` 为 `a*b`。
- 透视近/远平面：z=-near → NDC -1，z=-far → NDC +1。
- `look_at` 正交性：三个视图轴长度为 1、两两正交；目标在视图空间位于 -Z 方向。
- Euler→矩阵：绕 Z 90° 把 +X 映到 +Y。
- 叉积手性：`X×Y = Z`，反序得 `-Z`。
- 零向量单位化返回零，不产生 NaN；非零向量 (3,4,0) → (0.6,0.8)。
- 网格索引全部落在顶点范围内；每三角形 `cross(e1,e2)` 与存储法线同向（CCW）；法线长度为 1。
- 默认值与场景装配：相机 fov、投影光、纯色材质、实体可见性、场景追加计数。
- 四元数：单位元中性；乘法结合律；绕 X/Y/Z 90° 旋转向量与 `mat4_rotate_x/y/z` 矩阵逐元素对齐；Euler 与 `mat4_trs` 旋转部分一致；归一化后模长为 1、零/近零回退单位；取逆复合回到单位、向量旋转可还原；slerp 端点/中点（π/4 绕 Z）/反平行；Mat4↔Quat 旋转往返；零长度逆与零轴角安全。

## 未做 / 受限项

- **[done] 四元数运算**：`Quat` 乘法、共轭、归一化、点积、逆、向量旋转、矩阵互转、slerp 已在 `Bmath.wang` 实现（见上「四元数」清单）；Euler ↔ Quat ↔ Mat4 旋转路径互通。
- **[planned] 网格扩展通道**：切线/副切线、骨骼权重与关节索引、形变目标（morph target）、LOD 与 16-bit 索引压缩，均未实现。
- **[planned] 网格序列化**：Mesh 尚不支持存盘/读盘；JSON 装载由 editor 车道 `scene_io` 对接。
- **[planned] 变换层级**：当前 `Transform` 为本地扁平变换，未实现父子层级与世界矩阵递推；世界矩阵组装留给 render 车道。
- **[partial] 数学内置在各后端的可用性**：`Math.Sqrt/sin/cos/tan/atan2/pi` 在解释器可用；wang2cpp C++ 运行时已注册同名实现；Cranelift 原生 AOT 经运行时 extern 钩子（`wang_math_*`）接入，本车道未做 native 端到端渲染验证，native 实测结论以 render 车道为准。
- **[blocked] 宿主 FFI**：未使用任何 `extern` / DLL import；引擎数据层纯算术，符合仓库硬约束。

## 检查器修复记录（wang-core，非 BlackEngine Wang 文件）

实现过程中发现并修复了一个检查器顺序缺陷，位于 `crates/wang-core/src/checker.rs`：

- **现象**：模块 B 的字段类型引用从模块 A 导入的结构体（如 `bmath.Vec3`）时，报 `module \`bmath\` has no struct or interface \`Vec3\``。
- **原因**：签名收集按模块加载顺序逐个解析字段类型；被导入模块的结构体骨架尚未插入，限定名查找落空。
- **修复**：`collect_signatures` 改为两趟——先把所有结构体空骨架插入登记表，再逐模块解析字段/方法；新增私有方法 `prefill_struct_skeleton`。
- **验证**：`cargo test -p wang-core` 全量通过；BlackEngine core 用例全绿。

## 其他车道边界

- `src/render/*`、`src/ui/*`、`src/editor/*`、`src/game/*` 由对应车道拥有；本车道只按 §4.1/§4.2 签名提供数据与数学。
- render / ui 测试文件已把 `@version("1")` 放在全部 `import` 之后，符合 §2 语法约定；套件当前 37/37 通过。
