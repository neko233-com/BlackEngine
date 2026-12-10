# RENDER lane notes — 3D software raster pipeline (pure Wang)

本车道交付 BlackEngine 的纯 Wang 3D 软件渲染管线：光栅化、着色、阴影映射、场景管线、后端注册表与可独立运行的 3D 演示。签名以 `docs/interface-lock.md` §4.3 为准；平台矩阵见 §6。

## 交付文件

- `src/render/raster.wang` — `Vertex` / `RasterStats` / `draw_triangle`（重心坐标 + 1/z 深度缓冲 + 背面剔除 + 视口/包围盒剪裁）、`draw_line`、`project`。
- `src/render/shade.wang` — `lambert`（N·L + ambient）、`shade_color`（按亮度缩放 packed 0xRRGGBB）。
- `src/render/shadow.wang` — 光源方向正交光空间深度 pass（`List<float64>` 深度图）+ `shadow_factor` 查表（带深度偏移）。
- `src/render/pipeline.wang` — `render_scene(scene, cam, img, stats)`：view*proj、逐实体 TRS、近远裁剪、阴影 pass、逐三角形光栅化，统计 triangles/drawn/culled/pixels/ms_setup/ms_raster。
- `src/render/backend.wang` — 后端注册表：`soft` 为 `implemented`；`d3d12` / `vulkan` / `metal` / `webgpu` 返回明确错误文本，`backend_select` 不静默降级。
- `src/demo_cube.wang` — 可独立运行验证程序：地面 + 两盒 + 四棱锥，一盏方向光带阴影，透视相机，640×360 渲染两帧比对 hash，另跑 320×180 帧时间，落 PNG。
- `tests/render_raster.test.wang` — 光栅化用例（stats 零起点、三角形填内部像素、直线端点、project 前向点 inv_w>0）。
- `tests/render_pipeline.test.wang` — 管线用例（出像素并计数、同场景两帧 hash 一致、soft 成功其余后端显式失败）。

## 验证记录（本机实跑）

```powershell
$w = "C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
& $w check src\render\raster.wang
& $w check src\render\shade.wang
& $w check src\render\shadow.wang
& $w check src\render\pipeline.wang
& $w check src\render\backend.wang
& $w check src\demo_cube.wang
& $w test . -j 4
& $w build-bin src\demo_cube.wang --backend native --no-plugins -o build\demo-cube
.\build\demo-cube\blackengine.exe
```

`wang check` 六个 render 文件 + demo 全部 `ok`；`wang test . -j 4` 全绿（套件汇总 `79 passed, 0 skipped, 0 failed, 79 total`，其中本车道 10 个用例：raster 4 + pipeline 6）。

### Native AOT 演示产物（`build-bin --backend native`）

产物：`build\demo-cube\blackengine.exe`；落盘 PNG：`build\shots\cube.png`（640×360）。

运行原始 stdout（512 阴影图 + 2×2 PCF，光空间变换提到顶点阶段，Native AOT；backbuffer 复用）：

```
frame 640x360: triangles=32 drawn=16 culled=16 pixels=53060 shadow_texels=262144 ms_setup=5 ms_raster=15
frame 640x360: triangles=32 drawn=16 culled=16 pixels=53060 shadow_texels=262144 ms_setup=4 ms_raster=18
frame_hash_run1=-1883907129072982
frame_hash_run2=-1883907129072982
determinism=ok
frame_time_640x360_ms=24
frame_time_640x360_ms_run2=27
frame 320x180: triangles=32 drawn=16 culled=16 pixels=13258 shadow_texels=262144 ms_setup=4 ms_raster=7
frame_hash_320x180=-7582065361986335
frame_time_320x180_ms=12
png=build/shots/cube.png
```

### 量化指标（Native AOT，512 + 2×2 PCF，变换提顶点，backbuffer 复用）

| 分辨率 | triangles | drawn | culled | pixels | shadow_texels | ms_setup | ms_raster | 帧时间 ms | frame_hash |
|---|---|---|---|---|---|---|---|---|---|
| 640×360（run1） | 32 | 16 | 16 | 53060 | 262144 | 5 | 15 | 24 | -1883907129072982 |
| 640×360（run2） | 32 | 16 | 16 | 53060 | 262144 | 4 | 18 | 27 | -1883907129072982 |
| 320×180 | 32 | 16 | 16 | 13258 | 262144 | 4 | 7 | 12 | -7582065361986335 |

- **确定性**：同场景两次 640×360 渲染 `frame_hash` 相等（`-1883907129072982`），`determinism=ok`。320×180 hash `-7582065361986335`。
- **稳态帧时间 24–27 ms（<30 ms 目标）**：backbuffer 复用，不再每帧 `image_new`；ms 级定时器有抖动，两次 640 帧均在 30 ms 内。
- **PNG**：`build\shots\cube.png`（640×360）。

### 性能分层实测与瓶颈定位（本轮）

为定位 640×360 慢在哪一层，临时探针分别计时（native debug，53060 片元）：

| 环节 | 实测耗时 | 说明 |
|---|---|---|
| `image_image_new`（push 576k int + 230k f64） | 12–16 ms | 每帧新建 List 扩容；复用 backbuffer 后稳态不再付这笔 |
| `image.clear`（set 230k） | 4–6 ms | 复用帧缓冲每帧仍需清屏 |
| `image.plot` × 53060 | 1–2 ms | **plot 不是瓶颈**：边界检查 + pack 占比很低，无需 core 车道改 plot |
| 无阴影光栅其余（重心/透视插值/深度缓冲/着色） | 14–17 ms | 片元主循环，List 装箱访问为主 |
| 阴影深度 pass setup | 4–5 ms | 512×512 写原始深度 |
| 片元 2×2 PCF（4 tap） | ≈0–1 ms | 光空间变换提到顶点后，片元只剩 4 次查表 |

**本轮做的优化（全部在 `src/render/*`，未降阴影分辨率、未关阴影）**：
1. **光空间矩阵提到顶点阶段**：`render_scene` 每顶点一次 `mat4_point(light_vp, world)`，`Vertex` 携带 `lx/ly/lz` 光空间 NDC；光栅器透视校正插值后片元直接查表，不再每片元跑 4×4 矩阵（16 次 List 取值）。光栅化从优化前 47–58 ms 降到稳态 16 ms。
2. **预模糊方案被实测否决**：曾试深度 pass 后做可分离 3×3 盒模糊、片元单 tap；模糊 pass 额外 16–17 ms setup（262k 纹素 × 邻域读），比保留 4 tap 更慢，已回退。最终为顶点提变换 + 片元 2×2 PCF。
3. **量化深度未采用**：Wang `List` 元素是装箱 `Value` 枚举（f64/i64 都走同一套 Box+RefCell），改 `List<int64>` 不会去掉装箱访问，收益不确定，故未动。
4. **demo backbuffer 复用**：`demo_cube.wang` 两个 640 帧共用同一 `Image`（clear 代替 new），对标真实引擎常驻帧缓冲。

**残留瓶颈与下一轮建议（需 core 车道配合，本车道未改 core）**：
- 稳态 25 ms 里，无阴影片元主循环仍占 14–17 ms，主因是 Wang `List<Value>` 装箱访问（每次 get/set 走 RefCell 借用 + 枚举拆箱）。下一轮建议由 core 车道为帧缓冲/深度缓冲提供**预分配的类型化连续存储**（typed flat buffer，避免每元素装箱与 Vec 扩容），或在 AOT codegen 把数值列表降到原生 `Vec<f64>`/`Vec<i64>`；这是把片元主循环压下去的关键。
- 冷启首帧 41 ms 的 `image_new` 扩容成本，随常驻 backbuffer 自然消除；若 core 提供可复用缓冲，demo 也无需每帧构造。
- 未做 tile 分块、未做深度 mipmap、未做 PCSS；正交盒仍固定 ±8。

## 阴影映射矛盾排查与修复（本轮）

### 现象与矛盾

马里奥车道独立探针在 native 下测得遮挡点与非遮挡点 `shaded_factor=lit_factor=1.0`、`rgb_delta=(0,0,0)`，即阴影查表完全没生效；本车道早期报告的"on/off 全图均值 51 vs 55、差 31404 字节"是**全图均值口径，已被本轮单点证据推翻**，不再作为阴影生效的依据。

### 根因（均在本车道 `src/render/shadow.wang`，未改 `src/core/*`）

`shadow_depth_pass` 存在两处独立缺陷，外加一处比较方向/绕序问题：

1. **光空间矩阵漏乘（主因，深度写入侧）**：深度 pass 只把顶点经 `trs` 变到世界坐标，**没有再乘 `build_light_vp` 得到的光空间 view*proj**，直接拿世界坐标当 NDC 算 uv/深度。结果：地面三角形几乎写不进深度图，盒体写入的深度是与顶点 z 无关的常量；查表侧 `shadow_factor` 用的是正确 vp，两侧对不上，遮挡判定失效。修复：先 `trs` 到世界，再 `mat4_point(vp, world)` 取光空间齐次坐标，NDC x/y/z 全部由光空间 q 导出。
2. **重心边权重在三个顶点间错配**：深度 pass 的三条重心边 `e0/e1/e2` 与 `raster.wang` 的 `w0/w1/w2` 约定错位（环轮换），覆盖测试仍成立，但插值深度被拉到错误顶点，造成系统性**过遮挡**（地面绝大多数点被判 shadowed，stored 比查询点近 0.08 量级）。修复：边公式对齐 raster.wang——`w0` 对 v0、`w1` 对 v1、`w2` 对 v2。
3. **绕序符号归一与比较方向**：负绕序三角形权重取反、分母取绝对值（与 raster 一致）；遮挡判定改为"查询点 lz 比 stored+bias 更远 → 遮挡"，近光 NDC z 更小；未写入纹素存 1.0（远）读为 lit。
4. **退化 up 向量**：forward 与世界 up 近平行（点积绝对值 >0.95）时改用 X 轴 up，避免侧向量退化为零。

### 单点可复现证据（native，128×128 深度图，方向光直下，地面 6×6，盒位于 (0,0.5,0)）

| 采样点 | world | uv | 光空间 lz | 纹素 | stored 深度 | factor | 判定 |
|---|---|---|---|---|---|---|---|
| 盒正下方（遮挡） | (0.0, 0.0, 0.0) | (0.0, 0.0) | -0.2040133779264215 | (64,64) | -0.2709030100334449 | 0.0 | **shadowed** |
| 盒旁（开阔） | (2.0, 0.0, 0.0) | (0.0, 0.25) | -0.2040133779264215 | (64,80) | -0.2040133779264215 | 1.0 | **lit** |

遮挡点：查询地面 lz=-0.204，纹素存的是更近的盒顶 -0.271，`lz > stored+bias` → 判阴影；旁点 stored 与 lz 一致 → 受光。一组 shadowed、一组 lit。

### 逐片元采样（本轮第二轮）

第一轮修好阴影查表后仍是**逐顶点**求值：地面是 `mesh_plane(1)` 一个 4 顶点大四边形，四顶点都在阴影外，内部插值全 lit，地面看不到阴影。本轮把阴影因子从顶点阶段移到片元阶段：

- `Vertex` 携带世界坐标 `wx/wy/wz`；光栅器用与亮度相同的透视校正重心权重插值出片元世界坐标，再逐片元调 `shadow_factor`。
- 着色拆成 diffuse 与 ambient：`Vertex.shade` 只存 diffuse，片元阶段 `brightness = ambient + diffuse * factor`，**阴影只裁 diffuse，保留 ambient 地板**，遮挡片元不会压成纯黑。
- 固定深度 bias = **0.018 NDC z**（约 0.26 world-depth 单位，near 0.1 / far 30 正交盒），用于消除凸盒自身面与深度图之间的 acne；无 PCF。
- 新增光栅入口 `draw_triangle_shadow`（深度图/光空间 vp/分辨率/ambient 上下文）；冻结入口 `draw_triangle` 保留原签名，委托关闭阴影。

### 片元级 RGB 证据（native，128×128，直下光，地面 albedo 118,118,112，ambient 0.22）

| 采样点 | diffuse | factor | brightness | fragment RGB |
|---|---|---|---|---|
| 盒正下方（遮挡） | 1.0 | 0.0 | 0.22 | **(25, 25, 24)** |
| 盒旁（开阔） | 1.0 | 1.0 | 1.22（夹紧 1.0） | **(118, 118, 112)** |

两点明显不同：遮挡片元只留 ambient 地板的暗灰，开阔片元全亮。

### 第三轮：512 阴影图 + 2×2 PCF 去锯齿/斑点（本轮）

第二轮逐片元阴影落地后目视不合格：128×128 + 单纹素最近邻导致硬锯齿台阶与零星斑点碎块。本轮三项改动，全部在 `src/render/*`：

1. **分辨率 128 → 512**（`pipeline.wang` 的 `SHADOW_SIZE`）。取 512 而非 screen/2：保证小遮挡体在阴影图里可分辨；硬上限 1024。深度表 512×512 = 262144 纹素。
2. **2×2 PCF**（`shadow.wang`）：`shadow_factor` 在连续纹素坐标四角各打一次 tap，4 次结果平均，返回 lit 分数 ∈ [0,1]；边缘可出现 0.25 / 0.5 / 0.75 中间值，而非 0/1 跳变。`pcf_tap` 为私有 fn，纹素坐标在 tap 内 clamp 到图内。
3. **越界按 lit 处理**：`q.w <= 0` 或 `nx/ny` 越出 [-1,1] 直接返回 1.0（受光），**不读边界纹素**（不再把越界点 clamp 到边缘纹素采样，避免边缘拉出伪影条带）。未写入纹素初值 1.0（远）。

**bias 复核**：固定 bias = **0.018 NDC z**（NDC z 尺度与阴影图分辨率无关，正交 near 0.1 / far 30，约 0.26 world-depth 单位）。512 下图素脚注变小，同一 bias 仍可压住凸盒自身面 acne；未做斜率缩放 bias。

#### 单点与片元 RGB 证据（解释器探针 + native PNG 双重一致）

受控场景（直下光、地面 6×6、盒在 (0,0.5,0)、albedo 118,118,112、ambient 0.22）：

| 采样点 | world | factor | fragment RGB |
|---|---|---|---|
| 盒正下方（遮挡） | (0.0, 0.0, 0.0) | 0.0 | **(25, 25, 24)** |
| 盒旁（开阔） | (2.0, 0.0, 0.0) | 1.0 | **(118, 118, 112)** |

`build\shots\cube.png`（native 640×360）实采像素：

| 位置 | 像素坐标 | RGB |
|---|---|---|
| 蓝盒投下的阴影地面 | (340, 210) | **(25, 25, 24)** |
| 盒旁开阔地面 | (430, 180) | **(118, 118, 112)** |

两点 RGB 明显不同，暗区与探针 factor 一致，排除纯光照衰减（同一地面 albedo、同一 diffuse 项，差值只来自 factor）。

#### 边缘梯度（横穿盒 +x 阴影边，12 点细步长，size 128 探针）

| 世界 x | factor |
|---|---|
| -0.900 | 1.0 |
| -0.736 | 1.0 |
| -0.573 | **0.5** |
| -0.409 | 0.0 |
| -0.245 | 0.0 |
| -0.082 | 0.0 |
| 0.082 | 0.0 |
| 0.245 | 0.0 |
| 0.409 | **0.5** |
| 0.573 | 1.0 |
| 0.736 | 1.0 |
| 0.900 | 1.0 |

两侧边缘各出现一个 0.5 中间值（PCF 2×2 单级柔化），不是 0/1 硬跳；连续从 lit → 0.5 → occluded 再 occluded → 0.5 → lit。

#### 性能结论（详见上节"性能分层实测与瓶颈定位"）

光空间变换提到顶点阶段后，稳态 640×360 帧时间 **24–27 ms**（backbuffer 复用，<30 ms 目标），光栅 15–18 ms、setup 4–5 ms。预模糊单 tap 方案实测反而多 16–17 ms setup，已否决；深度表量化因 Wang List 装箱未采用。剩余片元主循环成本来自 core 层 `List<Value>` 装箱访问，需 core 车道提供类型化连续存储后再压。

#### 残留限制（如实标注）

- **轮廓台阶仍是光栅覆盖别名**：PCF 只柔化深度查表的边缘；遮挡体/地面在屏幕上的三角形覆盖边缘仍由软件光栅器逐像素决定，剪影处可见台阶（非阴影图伪影）。真正连续软边需 PCSS 或预模糊阴影图。
- 无深度图 mipmap、无 PCSS/接触角软阴影、无斜率缩放 bias；正交盒固定 ±8，超出被裁；无点/聚光阴影。

### 回归测试

- `shadow_factor_occludes_under_box_keeps_open_ground_lit`：平面 + 上方盒子 + 方向光，盒正下方 `factor < 0.8`、盒旁 `> 0.95`，64×64。
- `large_quad_interior_non_vertex_picks_up_shadow`：大四边形地面**内部非顶点位置**（(0.1,0,0.1)，在盒足迹 [-0.5,0.5] 内、不在 `mesh_plane(1)` 的 ±3 顶点上）盒下 `factor < 0.5`、盒旁 `> 0.95`。
- `shadow_edge_has_pcf_intermediate_values`：横穿盒阴影边采 16 点，断言落在 (0.05,0.95) 中间值的采样点 ≥ 2（PCF 边缘存在非 0/1 分数）。

### 验收目视（`build\shots\cube.png`，640×360，512 + 2×2 PCF）

蓝盒下方及其左侧（朝光源反方向的地面）有一块可见暗区，暗区落位在蓝盒左缘与底边贴地处；红/蓝盒体面干净，地面上无孤立漂浮的斑点碎块、无棋盘条纹。放大复核：阴影边缘有 0.5 过渡纹素，剪影轮廓仍带光栅覆盖台阶（见残留限制）。暗区来自蓝盒在方向光下投到地面的阴影，已由上方实采像素 (25,25,24) vs (118,118,112) 与 factor 证据归因。

### 核对结论：core 侧无缺陷

`bmath.wang` 的 `mat4_ortho`（z 行 `-2/(f-n)`、平移 `-(f+n)/(f-n)`）、`mat4_look_at`（标准 gluLookAt）、`mat4_point`（标准 M·p，正交 w=1）参数序与约定均正确；本轮**未改动** `src/core/bmath.wang`、`src/core/scene.wang`，无需其他车道改 core 行。

### 残留限制（如实标注）

- **[partial] 阴影质量**：2×2 PCF 单级柔化、固定 bias 无斜率缩放、无 PCSS/连续软阴影；大倾角面或精细几何上仍可能有零星 acne；正交盒固定 ±8，超出会被裁；无点/聚光阴影。
- 无深度图 Mipmap、无立方体点光源阴影；轮廓台阶仍是光栅覆盖别名（见第三轮残留）。

## 能力清单与状态

### raster.wang — `[implemented]`

- `Vertex { x, y, z, inv_w, nx, ny, nz, u, v, shade, wx, wy, wz, lx, ly, lz }` — 屏幕/齐次坐标、法线、UV、diffuse 亮度、片元世界坐标、顶点预投影的光空间 NDC 坐标（供片元阴影查表，避免片元再跑光空间矩阵）。
- `RasterStats { triangles, drawn, culled, clipped, pixels }` — 光栅化计数。
- `raster_stats_new()` — 零起点统计。
- `draw_triangle(img, a, b, c, flat, stats)` — 冻结入口，关闭阴影；背面剔除、包围盒剪裁、重心覆盖、透视校正 1/w 插值、float64 z-buffer。
- `draw_triangle_shadow(img, a, b, c, flat, stats, depth, size, light_vp, shadow_on, ambient)` — 阴影入口；插值片元世界坐标后逐片元 `shadow_factor`，`brightness = ambient + diffuse * factor`。
- `draw_line(img, x0, y0, x1, y1, color)` — Bresenham 直线，越界像素由 `image.plot` 丢弃。
- `project(cam, vp, p, w, h)` — view*proj 投影到像素坐标；返回 Vec4（x/y 像素、z=NDC、w=inv_w）；`w<=0` 返回 inv_w=0 的远点。

### shade.wang — `[implemented]`

- `lambert(n, light_dir, intensity, ambient)` — `light_dir` 为光线传播方向（朝向场景，如太阳向下向量）；点积取朝向光源反向量；`max(0, N·L)` 漫反射 + ambient 地板，结果夹到 [0,1]；零法线只给 ambient。
- `diffuse(n, light_dir, intensity)` — 仅漫反射项 `max(0, N·L)·intensity` 夹紧 [0,1]；ambient 在阴影乘法之后再加，供逐片元阴影使用。
- `shade_color(base, k)` — packed 0xRRGGBB 按 k∈[0,1] 逐通道整数缩放并夹紧到 0..255。

### shadow.wang — `[partial]`

- `build_light_vp(light)` — 方向光正交光空间矩阵；光源位于 `-dir·dist`，ortho 盒 ±8。
- `shadow_depth_pass(scene, light, size)` — 从光视角渲染 `size×size` 深度图（`List<float64>`，存光空间 NDC z，近光更小）；三角形包围盒 + 重心填深度取最小。
- `shadow_factor(depth, size, light_vp, world)` — 公开入口：世界点经光空间矩阵投影后委托 `shadow_sample`；2×2 PCF，固定 bias=0.018 NDC z，返回 lit 分数 ∈ [0,1]。
- `shadow_sample(depth, size, nx, ny, lz)` — 片元查表：输入已投影的光空间 NDC 坐标，2×2 PCF 四 tap 平均；`q.w<=0` 或越出 [-1,1] 按受光处理，不读边界纹素；返回 1.0 全亮 / 0.0 全遮挡 / 边缘 0.25·0.5·0.75。
- **受限**：PCF 仅 2×2 四 tap，无 PCSS / 连续软阴影；正交盒范围固定 ±8，场景超出会被裁；无深度图 Mipmap、无立方体点光源阴影；轮廓台阶仍是光栅覆盖别名。
- **落地验证**：见第三轮证据——盒下片元 RGB `(25,25,24)`、开阔片元 `(118,118,112)`；边缘 0.5 中间值；三条阴影回归用例通过。早期全图均值口径（51 vs 55、差 31404 字节）已废弃，不作为依据。

### pipeline.wang — `[implemented]`

- `RenderStats { triangles, drawn, culled, pixels, shadow_texels, ms_setup, ms_raster }`。
- `render_stats_new()` — 零起点统计。
- `render_scene(sc, cam, img, stats)` — 构建 view*proj（`mat4_look_at` × `mat4_perspective`）；阴影 pass；逐实体 `mat4_trs`；近平面（clip w≤0）与远平面（NDC z>1）裁剪；视图空间背面剔除 `N·(eye−P)<0`；逐顶点算 diffuse 并预投影光空间坐标，逐片元叠加 ambient × 阴影因子；交光栅化；stopwatch 分段记 setup / raster 毫秒。
- **统计口径**：`triangles` 为场景参与处理的三角形总数；`culled` 为管线裁剪/背面剔除数；`drawn` 为实际进入光栅化的三角形数；`pixels` 为写入帧缓冲的片元数。

### backend.wang — `[implemented]`（注册表），非 soft 后端 `[blocked]`

- `backend_names()` — `["soft", "d3d12", "vulkan", "metal", "webgpu"]`。
- `backend_status(name)` — `soft` → `implemented`；其余返回 `blocked: <reason>`。
- `backend_select(name)` — `soft` 返回 `""`；其余返回非空错误文本；**绝不静默回退到 software**。
- 阻塞原因（对齐 §6 平台矩阵）：
  - `d3d12` `[blocked]` — 需要 Wang native FFI；`extern` 目前仅解释器可用，AOT codegen 拒绝。
  - `vulkan` `[blocked]` — 无 NDK 交叉工具链（`wang targets` 报缺编译器）。
  - `metal` `[blocked]` — 无 Xcode 交叉工具链。
  - `webgpu` `[blocked]` — 需 wasm 宿主 GPU 桥；`wang build --target wasm` 仅带软件路径。

### demo_cube.wang — `[implemented]`

- 场景：XZ 地面（缩放 6×6）、红盒、绕 Y 旋转 0.5 的蓝盒、四棱锥；方向光 `(-0.45,-1,-0.3)` 单位化，intensity 1.0，ambient 0.22，阴影开启；透视相机 (3.6,2.6,5.6) 看向 (0,0.2,0)，fov 55°，near 0.1，far 100。
- 640×360 两帧比对 hash，320×180 记帧时间；后端矩阵全量打印；`image.save_png` 落 `build/shots/cube.png`。

## 未做 / 受限项

- **[planned] 高级着色**：无镜面高光 / 粗糙度 / 法线贴图 / 切线空间 / 自发光调制 / 透明混合与 alpha 排序；当前为不透明 Lambert 漫反射。
- **[planned] 光栅化增强**：无 mipmap、无纹理采样（UV 已透传但未接贴图）、无 MSAA、无细分/几何着色、无背面线框模式。
- **[partial] 阴影**：2×2 PCF 单级柔化，无 PCSS/连续软阴影；正交盒固定 ±8；方向光以外的点/聚光阴影未实现。
- **[planned] 管线能力**：无场景图层级世界矩阵递推、无遮挡剔除（视锥剔除外的三角形才裁）、无实例化、无后期处理（后处理/色调映射/抗锯齿）。
- **[blocked] GPU 后端**：D3D12 / Vulkan / Metal / WebGPU 均受 §6 平台矩阵阻塞，原因见上；软件光栅器为本车道唯一在本机跑通的后端。
- **[partial] 后端打包**：`build-bin --backend vm` 的解释器捆绑路径当前不解析外部 import（打包缺口，属 wang/打包车道）；Native `--backend native` 路径本机实测可出图。

## 其他车道边界

- `src/core/*`（bmath/scene/image/png）由 CORE / 整合者车道拥有，本车道只按 §4.1/§4.2/§4.3 签名调用，未改动。
- `src/platform/backend_*.wang` 由 platform 车道拥有，与本文件 `src/render/backend.wang` 互不相关；`src/ui/*`、`src/game/*`、`src/main.wang` 分属对应车道。
- 测试文件 `@version("1")` 位于全部 `import` 之后，符合 §2 语法约定。
