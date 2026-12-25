# 规模与上限：AAA 视角

BlackEngine 的目标是通用游戏引擎，但“65535 上限”不能一概而论：有些是协议/数据表示上限，有些是内容容量上限。本文把两类分开，并记录当前离 3A 内容规模仍差的环节。

后续验证范围按项目决定收敛为 **Windows 与 macOS**；Linux 不再作为本轮及后续默认验证宿主。本轮只在 macOS Apple M4 实测，Windows 未复跑。

## 1. 保留的协议/表示上限（不是场景容量）

这些值改变会破坏已发布的线格式、硬件接口或语义，不应为了“数字更大”而随意修改：

| 上限 | 位置 | 原因 |
| --- | --- | --- |
| 65535 | TCP/UDP 端口、版本修订号、音频 cue ID、行为状态 ID、面板内边距 | 协议字段宽度或既有线格式；不是可加载节点/三角形数 |
| 65536 | Q16 定点单位 `1.0`、RGB24 通道步长 | 定点与颜色编码语义 |
| 65536 | 输入按键掩码 | 双人同步协议按键位宽 |
| 0xFFFFFF | RGB24 颜色 | 24 位颜色表示 |

## 2. 本轮提高的内容容量

### ShaderGraph（`packages/BlackEngine-ShaderGraph`）

| 项 | 旧值 | 新值 |
| --- | ---: | ---: |
| 节点数 | 64 | 4096 |
| 节点 ID / 引用 | 255 | 65535 |
| 图文件 JSON | 64 KiB | 4 MiB |
| JSON 词元预算 | 8192 | 524288 |
| 标量/常量字段 | 不变 | 非负整数；Scalar 0..4000 千分比，Constant RGB24 |

验证：`tests/ShaderGraph.test.wang` 6/6 VM + 6/6 native；301 节点链、ID 65535、ID 65535 的事务编辑、4097 节点拒绝均通过；`tools/test-shader-graph.ps1` 输出 `{"ok":true,"interpreter":6,"native":6,"modules":3,"wgslBytes":1292}`。真实编译证据仍是既有 `Rim` 与全节点图，不随规模上限改变。

### VirtualGeometry（`src/graphics/VirtualGeometry.wang`）

| 项 | 旧值 | 新值 |
| --- | ---: | ---: |
| 自动建树三角形上限 | 4096 | 16777216 |
| 簇数量上限 | 未定义（实际受 4096 限制） | 1048576 |
| `group_size` | 1..64 | 1..1024 |
| 查找 | 逐簇线性扫描 | `VgMesh.index`（id→索引）与 `children`（父→子索引列表） |

验证：`tests/VirtualGeometry.test.wang` 7/7 VM + 7/7 native；4097 三角形、`group_size=1024`、4096 边界、单叶、非法参数、CPU 遮挡与全部旧用例通过；严格所有权 0 违规。层级选择与 `Render` 不再扫描全表簇。误差仍是“每层 +65536”的层级计数，不是实测几何偏差；分组仍按三角形顺序，不保证空间局部性。

## 3. 仍是 AAA 阻塞的环节（不得写成已支持）

| 能力 | 当前真实状态 | 影响 |
| --- | --- | --- |
| 场景/网格格式 | BE2 单场景最多 65536 个三角形（行为表时 65533）；已新增 BEM3 32 位分块后继（1048576 三角形 / 128 MiB），WebGPU 导入与运行已验，见 `docs/interface-lock.md` | 原生 Windows/macOS/iOS/Android 玩家与签名热更流尚未全部接收 BEM3；BEM3 目前仍解码成单个 VBO，未做 GPU 分块流式上传 |
| 软件光栅渲染器 | 纯 Wang CPU 光栅；帧预算只适合参考、测试与小场景 | 不是 3A 实时渲染路径；不能以它的帧率宣传 3A 性能 |
| GPU cluster shader | `VirtualGeometryGpu.CullShader()` + `web/virtual_geometry.mjs` → `drawIndexedIndirect`；OBJ→`VGSP`+`VGG1` 烘焙（5 簇/3 页/10 三角形）、异步加载、`player.mjs` baked 管线用真实顶点/索引绘制；完整 WebGPU Player 暂存包实测 `vgClusters=3`（叶簇）、`vgTriangles=10`、indirect `[0,3]`、无控制台事件、截图可见真实三角形；smoke 页面 `ok=true`、`reference=[1]`、`count=1`、`nonBlack=504`、error 0 | `pack-web.ps1` 受 retired Web 宿主门禁阻塞；真实 3D 任意深度场景/cluster raster/visibility buffer/原生 Metal/Vulkan/D3D12 未做；输出无序且 ID 需适配 u32 |
| VirtualGeometry streaming IO | 页容器、`FileSource` 文件读取、`PageSource`、事务式 `Streamer` 与异步并发加载器已完成；5/5 VM+native + Node 6/6 实测 | 异步文件系统/网络 IO、解压、优先级队列、GPU 上传与真实场景簇数据未做 |
| VirtualGeometry 遮挡剔除 | CPU 粗深度缓冲 `VgOcclusion` + `SelectOccluded` 已完成；7/7 VM+native 实测 | 无 GPU HZB、硬件遮挡查询接入、层级连续遮挡与引擎渲染接线 |
| GPU 光线追踪 / Lumen 级实时 GI | 未做；`RtProbe.wang` 只探测 Vulkan RT 扩展，AutoGi/APV/DynamicGi 是 CPU 探针/烘焙 | 没有 BLAS/TLAS、raygen shader、GPU compute GI、屏幕空间/硬件 RT 路径；DLSS 也没有接入 |
| 既有 CPU GI 预算 | AutoGi 默认 `max_triangles=4096`、`max_probes=128`（上限 4096）；APV 认证输入时 32 盒/16 灯/预算最多 8192 探针、文件上限 32768 字节 | 大场景需要 GPU 烘焙/分块/流式探针或更宽的认证格式 |
| 材质节点图编辑器/实时预览 | 未做 | ShaderGraph 目前是编译器 + CLI，还不是可视化编辑体验 |

## 4. 建议的落地顺序

1. **场景与网格格式扩容**：设计并实现 BE2 后继（32 位索引或分块场景），同步导入、烘焙、Web/Windows/macOS 玩家与 Worker，保留旧 BE2 读取迁移期。
2. **VirtualGeometry GPU 路径**：已落地 WGSL cull compute 核心、簇页二进制格式/事务式 Streamer、CPU 保守遮挡参考；下一步接异步 IO、GPU HZB/硬件遮挡、cull compute 到实际 indirect draw 和引擎渲染管线。
3. **GPU GI / RT**：先做硬件能力分支与明确拒绝，再按 Windows/macOS 各自后端实现 ray query / compute GI；未实现前继续明确标注 CPU 探针边界。
4. **内容工具**：ShaderGraph 可视化节点编辑器与实时预览、PBR 专用节点、顶点阶段图。

在这些完成并实测前，BlackEngine 不能宣称已具备 3A 全量内容规模或 3A 实时渲染能力。
