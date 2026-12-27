# VirtualGeometry（官方可选模块）

参考三js-nanites 的 cluster 层级与屏幕误差 LOD 思路，**不是 UE5 Nanite**。纯 Wang、int64 Q16 定点、确定性、无全局可变。

## 导入模型的自动分页

`tools/cook-scene.ps1` 把活动节点、模型实例和基础几何合并成完整三角形流。支持已有导入器能转换成该流的模型，包括 GLB 和经转换的 MMD 资产。无需给每个模型手写分页清单。模型索引、顶点顺序、颜色、材质、枢轴和角色绑定保持原样。

- 可放入 BE2 的场景保持原有文件字节，运行时也会分页。超过 BE2 容量时自动选择 BEM3，也可用 `-Bem3` 显式输出。每页最多 2,048 个三角形，尾页保留实际数量。一个场景最多 1,048,576 个三角形，超限会报错。独立签名更新仍遵守原 BE2 协议。
- 视锥测试使用完整包围球，考虑相机旋转、角色运动、枢轴和竖屏适配。无法通过同一个刚体变换安全判断的混合页保留绘制。分页本身不做减面、纹理降采样或分辨率缩放。
- iOS、macOS、Android、Windows 和 Web 按可见性创建 GPU 页，连续 60 帧不可见后可释放。GPU 在途命令仍持有资源。Linux 在打开场景时预留一块映射缓冲区，按首次可见写入各页，后续只更新姿态和光照常量。桌面音效使用 macOS 的 NSSound 或 Linux 的 SDL2。
- 运行时保留 CPU 场景数据。此路径的分页用于绘制和 GPU 上传，磁盘或网络上的独立页、层级 LOD 和误差阈值由下文的可选模块处理。光照探针、阴影和几何绘制的预算彼此独立。
- 跨平台原生 Embed 源码由 `Get-BeEmbedSource` 解析。Wang 1.0.5 对应提交 `3465f4ee56578bbb570256fe11b534818c506a25`。其他版本要求同版本发布标签。构建检查工作区版本和 ABI 头文件，缓存同时校验编译器和库摘要。Windows 已安装 SDK 继续验证发行包收据。

在引擎根目录运行以下无窗口回归。大场景用例通过真实 GLB 导入验证自动格式切换、尾页和损坏数据拒绝。

```sh
pwsh -NoProfile -File tools/test-geometry-pages.ps1
pwsh -NoProfile -File tools/test-scene-format.ps1
../wang/target/release/wang test tests/GeometryPages.test.wang --native --strict
node --test web/geometry-pages.test.mjs
```

## 接口

`ClusterAdd / TriAdd / BuildHierarchy / Select / SelectHierarchy / SelectFrustum / Render / MeshNew / CameraNew / CameraSetFrustum / QOne`，公开 API PascalCase。

- `Select`：保留的扁平阈值选择（向后兼容）。
- `SelectHierarchy`：cluster 层级切分——根簇 `error <= error_limit` 直接选中；误差更大的父簇细化到子簇；可见的无子叶簇必选；父簇被前向平面剔除时跳过整棵子树；结果按 id 稳定排序，循环层级与负阈值返回 `ok=false`。
- `SelectFrustum`：在层级切分上增加 Q16 定点视锥锥体剔除（方向归一化 + 对角 tan 保守包围盒 + 宽高比），`CameraSetFrustum` 设置 `tan_half_q16` 与 `aspect_q16`；宽高比越大横向保留越多，反向相机全剔除，非正参数拒绝。
- `BuildHierarchy(mesh, group_size, leaf_error)`：从 `TriAdd` 已登记的三角形列表自动建树。连续三角形按 `group_size`（1..1024）分成叶簇，逐层把相邻节点两两合并，取包围盒并集、三角形数求和，误差在较大子节点上每层加 65536（一个 Q16 世界单位）。奇数尾节点原样晋级，最终只有一个根。空簇列表、已有簇、非法参数、空/畸形三角形、超过 16777216 个三角形或超过 1048576 个簇均在写入前拒绝。分组按三角形顺序，不保证空间局部性；误差是层级计数，不是实测几何偏差。`VgMesh` 维护 `index` 与 `children` 映射，层级选择与 `Render` 不再逐簇扫描全部簇。

## 已验证（2026-12-25 更新）

- 扁平 golden：三簇注册 → error_limit=500 选中 1 簇；5000 选中 3 簇且 id 升序稳定；双跑 hash 一致。
- 层级 golden：root(1000) → child(100,500) → grandchild(10) 与独立 root(0)：limit 1000 选 `[10,40]` 5 tris；500 选 `[20,21,40]` 7 tris；50 选 `[21,30,40]` 6 tris；反向相机整树剔除为 0；循环层级与负阈值拒绝；`Render` 非黑且 `frame_hash != 0`。
- 视锥：aspect=1、tan=0.5 时侧向 20 单位的簇被剔除，aspect=4 时保留；反向相机为 0；方向向量 (3,0,0) 归一化后正常；非正 tan/aspect 拒绝。
- 自动建树：10 个三角形、`group_size=4`、`leaf_error=100` 生成 3 个叶簇（4/4/2）与 2 个父簇，根簇 id=5、`tri_count=10`、包围盒 `[65536, 11*65536]`、误差 131172；`error_limit` 0 / 65636 / 131172 分别选中 `[1,2,3]`、`[3,4]`、`[5]`，均覆盖 10 个三角形；双跑哈希一致。单叶、4097 三角形（旧上限之外）、`group_size=1024`、4096 边界及非法参数均覆盖。
- 严格所有权：`wang check src/graphics/VirtualGeometry.wang --ownership` 通过（4 模块、87 函数、8 结构体，0 违规）；原 `ClusterAdd`/`TriAdd`/`CameraSetFrustum` 签名不变，写入移入 `VgMesh`/`VgCamera` 方法。
- 双端：`wang test tests/VirtualGeometry.test.wang -j 1` 与 `--native` 均 7/7（含 CPU 遮挡用例）。
- GPU 簇剔除 compute 核心：`src/graphics/VirtualGeometryGpu.wang` 的 `CullShader()` 生成 WGSL compute（workgroup 64，group 0 binding 0 uniform 参数、binding 1 簇包围盒 48 字节、binding 2 原子计数、binding 3 输出 ID、binding 4 `DrawIndirect`）。`tests/VirtualGeometryGpu.test.wang` VM/native 各 2/2，严格所有权 0 违规。2026-12-25 macOS M4 Chrome 硬件 WebGPU（`apple metal-3`，非回退）实际派发 4 个簇，读回 `count=1 id0=1`，并写出 `DrawIndirect{indexCount:6, instanceCount:1, firstInstance:0}`。
- WebGPU 间接绘制与引擎接线：`web/virtual_geometry.mjs` 将 compute cull 与 `drawIndexedIndirect` 编入同一 encoder；索引缓冲按 `clusterId*6+corner` 编码，顶点着色器从 `vertex_index` 还原簇 ID。`web/virtual-geometry-smoke.html` 在 macOS M4 Chrome 实测 `ok=true`、`reference=[1]`、`count=1`、`ids=[1]`、draw `{indexCount:6,instanceCount:1,firstIndex:0,baseVertex:0,firstInstance:0}`、`nonBlack=504`、可见格红 `[242,51,51,255]`、两处被剔除格黑、WebGPU error 0。`web/player.mjs` 仅在 canvas 带 `data-virtual-geometry` 时异步加载 `virtual-geometry.json` 与全部 `page-*.vgp`、创建管线并把该 pass 编入同一场景目标再走后处理；缺省路径不加载资源。`node --test web/virtual_geometry.test.mjs` 8/8 通过（CPU 参考、打包、页头、异步加载并发/去重/错误、HTTP 错误、烘焙页/清单/取景、VGG1 几何解码/叶簇间接绘制、视图投影矩阵）。

## 流式页与 CPU 遮挡（2026-12-25）

- `src/graphics/VirtualGeometryStream.wang`：`Pages(mesh, clusters_per_page)` 按连续簇分页；`EncodePage` 生成小端二进制页（48 字节头、88 字节/簇、48 字节/三角形，int64 使用 zig-zag），`DecodePage` 校验魔数 `VGSP`、版本 1、范围、簇记录和精确长度。
- `PageSource` 是宿主 IO 边界；`FileSourceNew(root)` 读取 `<root>/page-<id>.vgp`（先 stat；缺件、非普通文件、符号链接或超限返回空字节，不终止宿主）。`StreamNew(pages, budget)` + `StreamStep(s, source, wanted, maxLoads, maxUnloads)` 按字节/数量预算加载、淘汰和复用页。Step 先读取并解码全部候选，再提交居民页、字节和计数；未知页、短包、坏头返回 -1 且保持上一状态。同步调用，不含异步文件/网络调度与解压。
- `VgOcclusion` 是粗粒度 CPU 深度缓冲（Q16 前向深度，-1 为空）；`OcclusionNew(width,height)` 上限 4096×4096，`OcclusionSet/Fill/Clear` 写入最近遮挡深度，`SelectOccluded(mesh,cam,error_limit,occ)` 只在 8 个角全部在视口内且投影像素矩形每格都有严格更近的遮挡时才剔除。宿主负责写入深度；模块不栅格化场景，也不是 GPU HZB。
- 验证：`tests/VirtualGeometry.test.wang` 7/7 VM + 7/7 native（全遮挡、无遮挡、部分遮挡、非法缓冲）；`tests/VirtualGeometryStream.test.wang` 5/5 VM + 5/5 native（页往返、坏魔数/版本/截断、淘汰复用、预算限流、失败回滚、`FileSource` 文件页读取与缺件回滚）；两个模块严格所有权 0 违规。异步 `loadPagesAsync`、fetch 加载器与烘焙清单加载由 `node --test web/virtual_geometry.test.mjs` 6/6 覆盖。

## 烘焙资产与完整 WebGPU Player 运行时（2026-12-25）

- `src/graphics/VirtualGeometryBake.wang`：`FromMesh(scene.Mesh, group_size, leaf_error)` 把三角形投影到 Q16 XY 生成 `VgMesh` 并建树；`Manifest(pages, cluster_count)` 生成 `blackengine.vg/1` JSON（页 id、范围、字节数）。输入非 3 元组、空网格、越界索引/坐标或建树失败均拒绝。
- CLI `src/tools/VirtualGeometryBake.wang`：`wang run src/tools/VirtualGeometryBake.wang -- input.obj out_dir [group=4] [leaf_error=0] [per_page=2]`。用 `ObjLoader` 读真实 OBJ 网格，写出 `virtual-geometry.json`、`page-<id>.vgp` 和 `virtual-geometry.bin`（`VGG1`：magic/version/顶点数/索引数 + f32 xyz + u32 索引）。示例 10 三角形 OBJ 输出 `{"bytes":1928,"clusters":5,"ok":true,"pages":3,"triangles":10}`。
- `web/virtual_geometry.mjs` 增加 `decodePage`（校验并解析 VGSP 簇记录）、`loadBakedClusters(manifest, loadPage, options)`（异步并发读取、按清单校验页头与字节数、`geometry:true` 时只取叶簇并以 `triStart*3/triCount*3` 生成真实索引区间）、`decodeGeometry`（`VGG1` 校验）、`frameCamera`（按包围盒三维取景）和 `frameViewProj`。`web/player.mjs` 读取清单、异步页和 `virtual-geometry.bin`，创建 `baked:true` 管线并用真实顶点/索引缓冲 + 间接绘制；上传后写 `canvas.dataset.vgClusters` / `vgPages` / `vgTriangles`。旧的 proxy 四边形管线保留给 `web/virtual-geometry-smoke.html`。
- 完整 WebGPU Player 运行时验收（macOS M4，Chrome WebGPU `apple metal-3`）：用 `build/vg-player` 暂存完整运行时文件（`player.mjs`、`player.wgsl`、`virtual_geometry.mjs`、`virtual-geometry.wgsl/json/bin`、3 个页、216 字节 BE2 `base.bemesh`、纹理/音频占位），`node web/verify-player.mjs build/vg-player` 输出 `Virtual geometry OK: clusters=5 pages=3 bytes=1928 triangles=10 vertices=30`。真实浏览器运行读回：`state=playing`、`vgClusters=3`（叶簇）、`vgPages=3`、`vgTriangles=10`、`quality=high`，连续帧累计 compute 13 次、`drawIndexedIndirect` 13 次且参数 `[0,3]`、控制台事件 `[]`；640×360 截图可见烘焙几何的真实三角形叠加在基础场景上（非代理四边形）。
- `tools/pack-web.ps1` 已增加 `-VirtualGeometry <目录>`：校验清单/页文件、复制到包、注入 `data-virtual-geometry`、清理旧页并把 `virtual_geometry.mjs`/`virtual-geometry.wgsl` 纳入 host/known 列表；`web/verify-player.mjs` 在存在清单时校验所有页。**当前包脚本仍被 `Assert-BeEmbedHostRequired "Web"` 的 retired Wang C++ emitter 门禁拦截**，所以本轮完整 Player 验收使用同一运行时文件的受管暂存目录，而非 `pack-web.ps1` 产物；解除门禁需要完成 wang-embed 迁移。
- `node --test web/virtual_geometry.test.mjs` 现为 6/6（新增烘焙页解析、清单异步加载、`frameCamera`）。

## 边界

- `[partial]` GPU cluster culling + indirect draw：WGSL compute、WebGPU `drawIndexedIndirect`、CPU 参考、OBJ→VGSP+VGG1 烘焙资产、异步页/几何加载、完整 WebGPU Player 运行时真实三角形 overlay 与像素/读回证据已完成；`pack-web.ps1` 因 retired Web 宿主门禁未跑通，真实 3D 簇几何（VGG1 顶点已支持任意 xyz，当前示例为 z=0 平面）/cluster raster/可见性缓冲与原生 Metal/Vulkan/D3D12 后端未做。
- `[partial]` streaming IO：页格式、`FileSource`、宿主 `PageSource`、有界事务式 `Streamer`、异步并发加载器与测试已完成；异步文件系统/网络 IO、解压与 GPU 上传未接。
- `[partial]` 遮挡剔除：CPU 粗深度缓冲 `VgOcclusion` + `SelectOccluded` 已完成；GPU HZB/硬件查询接入与引擎渲染接线未做。
- `[planned]` 遮挡剔除、屏幕投影/真实视锥、多材质、真场景与相机接线；当前 Q16 前向平面仅保守可见性。
- `[planned]` 空间连贯聚类与实测几何误差；`BuildHierarchy` 目前按三角形顺序分组，误差按层级递增。
- 网络中断导致原参考仓库未实际读取，借鉴点来自公开思路；未读取到仓库内容时如实标注。
