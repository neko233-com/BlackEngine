# BlackEngine 架构（v0.3.0 实况）

本文描述**已经落地并实测通过**的结构。计划中的能力一律标 `[planned]`，不做"写完再看"的文档先行。

## 分层

```
宿主边界  platform/          OS/GPU 只经此层；未实现后端显式报错，不静默降级
框架层    render/ ui/ editor/ 光栅管线、UI framework、编辑器外壳
核  心    core/              数学、场景数据、帧缓冲、PNG
游戏层    game/             3D 平台跳跃样例（消费全部下层）
入口      main.wang          平台矩阵 + 确定性帧；tools/be.ps1 是本地 CLI
```

依赖方向单向向下，禁止反向 import：`core` 不认识 `render`，`render` 不认识 `ui`，`platform` 不认识任何上层。

## 模块职责

| 模块 | 文件 | 职责 | 状态 |
|---|---|---|---|
| core | `Bmath.wang` | Vec2/3/4、Mat4（列主序）、Quat、Rect、`mat4_ortho/look_at/perspective/trs/point` | 已实现 |
| core | `Scene.wang` | Transform/Mesh/Material/Light/Camera/Scene + 程序化 `mesh_cube/plane/pyramid` | 已实现 |
| core | `Image.wang` | RGB8 + float64 深度缓冲、rect fill、alpha blend、`frame_hash` | 已实现 |
| core | `Png.wang` | PNG 编码（stored DEFLATE、手写 CRC32/Adler32、无全局状态） | 已实现 |
| render | `Raster.wang` | 重心坐标光栅、1/z 深度、背面剔除、裁剪、`project` | 已实现 |
| render | `Shade.wang` | Lambert + ambient，按亮度缩放 packed RGB | 已实现 |
| render | `Shadow.wang` | 正交光空间深度 pass + 查表 | 已实现（逐片元采样） |
| render | `Pipeline.wang` | `render_scene(scene,cam,img,stats)` + RenderStats | 已实现 |
| render | `Backend.wang` | 后端注册表（soft/vulkan/metal/webgpu；[D3D12 离屏诊断](windows-graphics.md) 不在运行时注册表） | soft 已实现，其余显式拒绝 |
| ui | `Text.wang` `Atlas.wang` | 5x7 点阵字体、字形图集 | 已实现 |
| ui | `Batch.wang` | atlas-only + 顶点色合批，几何恒为 1 批 | 已实现 |
| ui | `Canvas.wang` `Event.wang` `Widgets.wang` | 锚点布局、射线检测、控件集、两遍绘制 | 已实现 |
| platform | `Platform.wang` + 7 后端 | `platform_names/status/caps/open/close/present/poll_events` | 1 实现 / 6 拒绝 |
| editor | `Editor.wang` `SceneIo.wang` `RunEditor.wang` | 五区布局、脏标记合批、离屏视口、行式场景序列化 | 已实现 |
| game | `Level.wang` `Mario.wang` `RunMario.wang` | 3D 平台跳跃：物理、金币、胜负、跟随相机、HUD | 已实现 |

## 关键设计决定

### 1. 渲染必须走 native AOT
解释器约 0.33 M ops/s，Cranelift native 约 300 M ops/s（约 900×）。一帧 640×360 光栅在解释器下要几十秒。所以：**渲染与游戏循环只跑 native**，`wang run` 只用于小尺寸单测（`tests/` 里所有渲染测试都是 32×24 ~ 64×64）。

### 2. 帧内零分配
帧缓冲预分配并跨帧复用，渲染过程不新建大对象。PNG 的 XOR 表曾用全局持有 → native 下每次调用重建 → 640×360 编码挂死 120s+；现改为本地建表 + 串参数下传，561 ms 正常。这是"native 无全局可变状态"的硬约束直接后果。

### 3. 后端不静默降级
`platform_open` 对未实现后端 `throw` 带原因的错误文本（`graphics: backend "vulkan" not available in this build` 等）。用户拿到的是"明确不可用"，不是"黑屏但没报错"。

### 4. UI 合批按图集 + 顶点色
Unity UGUI（对照对象）的经典性能病是 per-widget draw call、每帧全量重建 Layout、文字逐控件单独绘制。BlackEngine 的做法：
- 合批键只有 atlas + 顶点色 → 一屏几何**恒为 1 个 draw call**（50/200/500/1000 控件都是 1）
- 脏标记：只有子树变化才重建，编辑器实测面板重建 4 ms → 复用帧 0 ms
- 两遍绘制：先几何 flush，再栅格化文字覆盖层（曾因为顺序反了导致文字被不透明矩形整层盖掉）
- **仍未解决**：文字逐控件栅格化（文字图集本身可合批，但每个 label 的栅格调用还在），已在 `docs/bench.md` 列为待办

### 5. 确定性
模拟是 `(state, dt)` 纯函数，渲染无时间依赖。同一场景两次渲染 `frame_hash` 逐位相同，native 与解释器也逐位相同。所有验收都靠这个 hash 做回归。

## 平台策略

只有一个能真跑的原生后端：Windows x64 软件光栅。这不是妥协后的偷懒——真 GPU 后端需要 Wang 提供原生 FFI / DLL import，而 AOT 侧目前显式拒绝 `extern fn`。`AGENTS.md` 写明这是 2.0 规划。

执行口径：wasm 产物**只服务 web（浏览器）目标**，是实验性单帧校验路径，不可实时；其余平台（Windows / Android / iOS / Switch / 微信）均为原生执行路径，不经 wasm。

因此本轮的诚实结论是：**引擎架构是跨平台的（后端注册表 + 单接口 + 显式拒绝），可运行平台只有 1 个原生后端 + web 单帧校验**。完整矩阵见 `README.md` 与 `docs/platforms.md`。

## 与 Wang 工具链的关系

BlackEngine 是 Wang 的第一个真实消费者，本轮反向推动了 8 处语言/工具链修复（AOT 浮点 math 族、`List.join`、大字符串拼接、`Sys.FsSeek`、跨模块结构体两趟预注册、`Os.Args()` 在 AOT 丢参、watch 真实 mtime、逐片元阴影所需的插值量）。这些改动在 wang 仓，不在本仓。

## 路线

`[planned]`：
- 真 GPU 后端（依赖 Wang DLL import / `extern fn` AOT 支持）
- 骨骼动画、材质图、后处理
- 场景资产格式（`.beasset` 打包、异步加载）
- 输入设备层（键鼠/触摸/手柄统一事件泵）——当前事件是内存队列，未接宿主窗口
- `.wanglib` 热更插件宿主接线（语言侧已具备 `hot var` 字段级迁移）
- 编辑器可交互编辑（Inspector 只读、gizmo 不可拖拽、Play 不跑模拟，均为 `[planned]`）

## Threading

See [threading.md](threading.md): logical Game/Render/RHI lanes with solo/paired/split physical topologies and WebGL single-thread transparency.
