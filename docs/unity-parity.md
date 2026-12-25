# BlackEngine 与 Unity 6 及以上生态的功能对照

按 [Unity 6 官方包目录](https://docs.unity3d.com/6000.0/Documentation/Manual/PackagesList.html) 的常见工作流查找 BlackEngine 能力。表中只记录链接所列版本、宿主和用例。名称相似不保证资源格式、脚本 API、画质或性能等价。

规模上限与 3A 差距单独审计于 [规模与上限](scale-limits.md)：协议/表示上限与内容容量不混用。

## 当前可复用能力

| Unity 常用概念与项目需求 | BlackEngine 入口与已有证据 | 待验或限制 |
|---|---|---|
| 3D 角色、Skinned Mesh Renderer 与 Animator | [wang-gltf 与 SkinnedMeshRenderer](../examples/ChronoArena/FullBody.md) 用原创 GLB 验证 29 个关节、9 段动作和内嵌 PNG。[MMD 导入](mmd-models.md) 支持 PMX、PMD 和 VMD。CLI 用源槽 2、0 的模型验证贴图、动作和 GUID | 场景 GUID 引用烘焙为静态网格。贴图解码与姿态采样不能证明成品 Player 的动态 MMD 渲染。特殊蒙皮近似需显式选择 |
| 2D Tilemap、Sprite 与骨骼 | [可选库](optional-packages.md) 包括 `tiled`、`aseprite`、`emitter`。临时项目的 Tiled 格号读取通过 VM 和 native。[Spine 4.3](spine43.md) 有骨骼与网格样例 | `emitter` 入口位于包外，独立依赖图仍失败。完整 Spine 编辑器导出和跨平台 GPU 绘制待验 |
| Canvas、文字与手牌 | [UI 预设](ui-presets.md) 覆盖小地图、状态条和背包。[文字动效、本地化](optional-packages.md) 各通过 16、12 项双端测试。[HandCanvas](../examples/HandCanvas/Duel.md) 在 M4 HD 验过键鼠接续、撤销和出牌后生成独立棋子 | 图鉴窗口仍受锁定的 `wang-gui v0.3.3` 所有权诊断阻塞。HD 结果只覆盖所测窗口 |
| Input System 动作与设备切换 | [Actions](input-actions.md) 映射按键、按钮和轴。[ChronoArena](../examples/ChronoArena/ActionMapping.md) 的改绑、短按、失焦和重连等用例在 VM 和 native 各通过 58 项 | 控制器使用离线快照。实体短按漏采率、按键到屏幕延迟和持续 120 Hz 待测 |
| Package Manager、模块与裁切 | [包计划](optional-packages.md) 返回声明增量和 Wang v2 锁候选。[模块配置](player-modules.md) 提供四档模块级裁切。高档实测保留 `action_timing`、移除 `motion`，中档保留两者 | 裁切单位为 Wang 源模块。其余候选库组合、平台安装与实际启动需分开验证 |
| Addressables 类资源加载、场景切换与更新 | [SceneAssets](scene-assets.md) 验证失败保留和共享引用。[原生探针](scene-gpu.md) 三轮切换的 HUD 校验值一致。[工程签名](project-signed-updates.md) 有错投拒绝用例，模块检查拒绝补回已裁模块 | 句柄删除不说明物理显存已释放。离线兼容性检查未覆盖线上下载和真机回滚 |

## 优先补齐的共用能力

按可复用范围从跨项目基础设施排到特定格式。每项都列出可以复验的完成条件。

1. **按实际依赖构建 Player。** 处理 `emitter` 的包外入口，复核其余本地库的实际导入图。在干净项目中对照 [Agent CLI](agent-cli.md) 计划、暂存源码和最终 WBC，确认删掉唯一调用方后相应库一并移除，缺锁时停止构建。
2. **资源切换与更新失败恢复。** 将共享纹理、字体和网格放入同一可升级工程，分别中断下载、替换和重新进入。核对 [GUID](asset-guid.md)、旧资源可用性、场景卸载后的句柄和成品版本，独立记录显存观测条件。
3. **输入与界面共用验收。** 解决图鉴锁定依赖的诊断，保留手牌和 3D 玩家的严格检查结果。在实体手柄上复测短按、重连、焦点恢复，分别记录采集、逻辑接受和呈现的时间来源。
4. **动态角色交付。** 用相同 PMX、VMD 和编号贴图对照 Inspector、运行时与打包后的 Player。核对移动后的引用、骨骼姿态、贴图槽位和缺图诊断，单列特殊蒙皮与透明材质的支持范围。

## 历史实测与状态口径

以下 A–C 表保留各轮原始数据和当时的未完成项。Windows Studio 预览、原生 Editor 和运行时分别验收。当前支持范围以对应模块的最新记录为准。

- `done` —— 本机实测通过，有可复跑命令与数字
- `partial` —— 部分可用，边界写在备注
- `planned` —— 未开始，不给时间承诺
- `not-planned` —— 明确不做，附原因

---

## A. 编辑器

2026-12-17 Windows Studio 预览入口为 `pwsh -NoProfile -File ./tools/be.ps1 studio`。交互和扩展边界见 [桌面操作指南](studio.md)。截图和真实窗口检查分别使用 `studio shots`、`studio smoke`。下面的状态区分了旧的离屏编辑器与新桌面宿主。

| Unity 功能面 | 状态 | 备注 / 证据 |
|---|---|---|
| Hierarchy 面板 | `done` | 实体树 + 选中高亮；层级嵌套 `planned` |
| Scene 视口 | `done` | 离屏渲染 + 网格地面 + 选中描边；视角操作 `partial` |
| Inspector 面板 | `partial` | 可编辑位置、欧拉旋转、缩放、RGB 与显隐，支持输入校验和撤销 |
| Console 面板 | `done` | 日志行渲染；过滤/搜索 `planned` |
| Project 面板 | `partial` | Studio 显示当前场景网格，尚缺完整文件浏览和资源导入 |
| 面板拖拽停靠 / 浮动 / 布局保存 | `partial` | 两套预设可拖动分隔条、保存和恢复尺寸，未接任意停靠 |
| Play / Edit 模式分离 + 回滚 | `partial` | 属性快照、历史隔离，未接游戏主循环 |
| Undo / Redo 命令栈 | `partial` | 选择、变换、颜色、显隐、增删、复制、相机挂载可逆。光照还未纳入命令栈 |
| Gizmo 拖拽 | `partial` | W/E/R 实时预览，手柄可锁定单轴。尚缺局部坐标系和多选 |
| 拖拽赋引用 | `planned` | — |
| 右键菜单 / 框选 / 多选 | `planned` | 多选数据结构已在（`selected` 列表），交互未接 |
| Prefab / 变体 | `planned` | — |
| 场景视图烘焙光照 | `partial` | 内置可选 `render/AutoGi`（默认关闭，`PlayerEnableGi`/`EditorEnableGi`/`RenderSceneGi` 显式开启）：自动场景包围盒/探针、太阳+天空、阴影遮罩、漫反射反弹、昼夜、可选方向反射/cubemap、lightmap 图集打包/膨胀；Player/编辑器视口实际消费并产生可验证画面差异；纯 Wang CPU，无 GPU compute、UV2/LUV 编辑器展平、PRT、cubemap 纹理或云烘焙 |
| 编辑器扩展 API | `partial` | Wang 菜单、快捷键、Inspector 操作和可注册的窗口。Lighting 与 Material 共用输入和绘制通道。未兼容 Unity C# 插件 |

## B. 运行时

| Unity 功能面 | 状态 | 备注 / 证据 |
|---|---|---|
| 软件光栅渲染（透视/深度/剔除/方向光） | `done` | 640×360 39 ms / 320×180 13 ms，debug native |
| 阴影 | `partial` | CPU 软件路径逐片元 2×2 PCF（512 图）；GPU 深度 pass + 2×2 PCF 已与软件逐点零误差（64×64，`gpu_shadow` 4/4 双端）；大核/PCSS/真场景接线 `planned` |
| VirtualCamera / CameraBrain（对标 Cinemachine） | `partial` | 临界阻尼跟随、dead zone、优先级混合、impulse 已落地：`tests/VirtualCamera.test.wang` 6/6（解释器 + native AOT，双跑逐位一致）；正交输出字段已带，编辑器/游戏接线 `planned` |
| Component 挂载模型 | `partial` | `core/Component.wang`：接口 + 注册表 attach/replace/detach/query/tick；热重载快照可移植；编辑器 `c` 键挂载 camera 组件、移动同步、删除卸载。8 测试（解释器 + native）。缺 archetype 与强类型 getter |
| Prefab / 运行时热更（新增、修改、换资源） | `partial` | `scene/Prefab.wang`：模板实例化 fresh id、diff add/modify/remove、asset 引用计数替换、YAML 编辑后对活实例热更（11 测试双端）。`runtime/HotReload.wang` 另加显式 store 的运行时新增 Prefab / override / 换贴图 / 版本快照回滚 + 离屏重渲染 hash 证明（13 测试双端）：base hash=3546452412691752，rollback 逐位回到 base；PNG 落盘、YAML 文件监听、AssetManager 句柄桥接 `planned`/`[blocked]` |
| Texture compression (BC / ASTC / ETC) | `partial` | BC1 编解码与纹理 asset 路径缓存/引用计数/换图落地；BC7 全 8 模式解码 + mode 0–7 逐模式编码（mode 0–3/7 单/多 subset 分区搜索、mode 4 rotation/index-mode 搜索、mode 5/6 独立 alpha 流；best 仍按 5/6 选优，另有全模式 optimal 选优）且六新模外部 oracle 逐像素一致；ASTC 完整 LDR/HDR 解码 + 单分区单平面 RGBA 多权重网格（4×4/4×3/3×4/4×2/2×4/3×3/2×3/3×2，9 配置选优）最小二乘编码，astcenc 5.0 解码逐字节验证；ETC2 4 模式解码 + 不透明编码（含 T/H/planar 扩展模式编码）+ EAC alpha 块/RGBA8 ETC2_EAC 编解码（detex oracle 一致）；`TexturePack` 支持 BC7/ASTC/ETC2 alpha 预乘加权 mip（ETC2 非不透明写 `0x9278`）；`TexturePack` 9/9、`TextureEtc2` 11/11、`TextureAstc` 27/27、`TextureBc7AllModesOracle` 8/8、`TextureBc7Encoders` 2/2、`TextureBc7` 10/10 VM+native。未实现：BC7 率失真/联合迭代、ETC2 punch-through 编码、ASTC 多 partition/dual-plane/HDR/大权重网格编码；真机 GPU 解码/采样未验证 |
| UI framework（Canvas/锚点/图集/合批/事件/虚拟列表） | `done` | 基础控件 200 个 640×360 整屏批次 = 1；虚拟列表 native AOT 实测：10 万/100 万驻留同为 20 行，640×360 P50 1.60 / P99 2.39 ms，`scroll_to_index` 三对齐落点 0 px，整屏批次仍 = 1；宿主 RSS 未测（引擎记账留存口径） |
| Text / Text3D（点阵 + 动态 TTF/OTF + 排版） | `partial` | 旧 5×7 ASCII 点阵与 BEF1 预烘焙图集保持不变；新增纯 Wang 运行时 TrueType/CFF：`DynamicFont` 解析 `glyf` 与 OpenType CFF1（Type 2 charstrings、子程序 bias、CID FDArray/FDSelect、三次转二次）、cmap 4/12、抗锯齿光栅化并缓存、换行排版与绘制、GPOS `kern` PairPos format 1/2 + Extension type 9 字距、GSUB `liga`/`rlig` LigatureSubst type 4 + Extension type 7 连字（按实际 glyphId 光栅化/推进），不生成静态图集；`FontHotLoader` 提供区域字体栈、逐字回退与 revision/checksum 事务式热替换；`tests/DynamicFont.test.wang` 9/9 VM+native（含 Noto Sans/Serif SC 与 STIX General OTF 真实字体、i18n 组合、字距与 `fi`/`ffi`/`ffl` 连字布局/像素/Store 对照、CFF PNG 输出）。Player/Editor 纯 Wang 宿主接线已完成（`Surface`/`EditorState` 内嵌 `FontStore`、locale 绑定切换、`PlayerAddText`/`EditorAddText` 覆盖层、失败/陈旧热更回滚；`tests/FontHostWiring.test.wang` 2/2 VM+native，默认无文本层帧不变）；边界：CFF2/`seac`/可变字体/GSUB 上下文与 mark/RTL/彩色字形与外部窗口/GPU 图集上传未做，详见 [动态字体](dynamic-font.md) |
| 3D 模型导入（OBJ） | `partial` | `scene/obj_load_text`：v/vn/vt、四种 f 索引写法、负索引、扇形三角化、顶点去重；6 测试（解释器 + native）。glTF 基础网格已落地；FBX/骨骼 `planned` |
| 骨骼动画 / 蒙皮 | `planned` | — |
| 粒子系统 | `partial` | CPU 模拟（重力/阻力/吸引子/平面碰撞/寿命与大小颜色曲线）+ SoA 零分配池 + 软件单批 billboard 提交；10 万粒子 640×360 native AOT P50 103.0 / P99 115.0 ms，池分配 0，draw call 1，160 B/粒子 ≈15.26 MB；另有 [VFX1 实例化绘制](player-particles.md)，D3D12 / WGL、Android GLES、WebGPU 世界与 Canvas，iOS Metal 仅导出待验，最多 4096 个；经典模拟器的 GPU compute 与实例化仍 `planned`，详见 `docs/particles.md` |
| Shader（Wang Shader `*.wshader` → SPIR-V / WGSL / MSL） | `partial` | 口径定案：**不兼容 HLSL，重设计自有语言 Wang Shader**（替代品不是方言）；自研 `wsc`（纯 Wang，独立仓库 `wang-shader-compiler`），SPIR-V / WGSL / MSL 三发射器，**无 DXIL/DXC 发射器**。W1 前端（词法/语法/AST/语义/注解/std140/format）在跑；W2 IR+反射 JSON / W3 SPIR-V / W4 WGSL+MSL / W5 真 GPU 联调全部 `planned`；内建 shader 预览图 `planned`。详见 `docs/shader.md` |
| ShaderGraph 节点图（对标 Unity Shader Graph / UE Material Graph 的可复用子集） | `partial` | 可选纯 Wang 包 `packages/BlackEngine-ShaderGraph`：`be.shadergraph/1` JSON DAG，拒绝重复键/未知字段/坏引用/环/多输出，稳定拓扑序、死节点裁剪、事务式数字编辑、CLI；统一 `vec4` 值，节点含 UV/时间/顶点色/RGB24 常量/千分比标量/纹理采样/四则/Pow/Sin/Saturate/OneMinus/Lerp/Output 可选 emissive；发射自包含 WGSL、GLSL 1.20、MSL 片元源码并给出绑定契约。2026-12-25 macOS M4：VM/native 各 6/6、严格所有权 0 诊断、`package-graph` 无诊断；支持 4096 节点、ID 1..65535、4 MiB 图文件；`Rim` 与全节点图 WGSL 在 Chrome 硬件 WebGPU 编译 0 错误，GLSL 在锁定 `wang-gui v0.3.3` OpenGL 编译链接成功，MSL 经 `MTLDevice.makeLibrary` 编译且 `fragment_main` 存在。未做节点编辑器、实时预览、PBR 专用节点、顶点阶段或完整管线绘制；不是 Wang Shader `*.wshader` 前端，详见 `packages/BlackEngine-ShaderGraph/README.md` |
| 后处理（Bloom/AA/色调映射） | `partial` | CPU 软件链路：Reinhard tonemap、bloom、vignette、saturation、gamma（6 测试，解释器 + native）；`render/PostVolume.wang` 加整数定点 brightness/contrast/saturation/vignette/bloom + tonemap，7 项越界拒绝、scratch 复用、双跑 hash 稳定（10 测试双端），与 CPU 基线 avg_diff=0.1393/max_diff=1；FXAA/LUT/景深与 GPU volume 通道 `planned` |
| 相机栈 / 多相机合成 | `partial` | `render/CameraStack.wang`：1~4 条目、priority 稳定排序、视口 10000 定点、solid/none clear、离屏 target、VirtualCamera 接线、零分配 resolve（9 测试双端，双跑 hash 一致）；skybox 无采样源 `[blocked]` |
| 物理（刚体/碰撞/关节） | `partial` | 只有 AABB 与平台跳跃用的简化碰撞，无刚体求解器 |
| 音频 | `planned` | — |
| 输入（键鼠/触摸/手柄） | `partial` | [工程输入及各平台边界](player-gamepads.md)；Windows [本机双开](test-sync.md)支持同步输入及 3D 姿态镜像，非公网多人服务 |
| 资源管线 / AssetBundle | `partial` | 引用计数句柄（多处 acquire，计数归零才释放）+ Map 路径索引缓存 + 缺失路径显式错误不 panic + 释放后可重载；新增同步/异步请求队列、内容代次/事件与 `manager_poll` FileWatcher 热刷新（`tests/AssetManager.test.wang` 8/8 解释器+native，含同 stamp/同大小仅哈希变化）；`Texture.wang` 异步/监听换像素保持句柄（`tests/TextureAsset.test.wang` 11/11 双端）；原生 Windows WGL+D3D12 玩家真实 GPU 读回（RTX 2080 SUPER，`tools/windows/build.ps1` probe 各 117 帧，`active.betex` 热替换/非法拒绝/离线恢复/BE4，同尺寸同 mtime 原子替换靠 file ID 检测，`texture-same-size-a/b/restore`；原生玩家在 GPU 接受后接入 `AssetManager` 监听索引/事件，probe `BE6 watched=3 reloads=3 events=3`）；Web 异步 LRU 缓存/监听 `web/asset_cache.mjs`（`node --test web/asset_cache.test.mjs` 3/3）并已接入 `web/player.mjs` 的 `asset()` 取资源路径；`web/texture_runtime.mjs` 管理 latest-wins GPU 纹理上传/过期销毁/失败保留（`node --test web/texture_runtime.test.mjs` 3/3），`web/player.mjs` 更新回调与 `?watch=assets` 轮询 `base.betex` 重上传已接入；真实 headless Chromium WebGL2 与 WebGPU 像素读回验证 `base.betex` 白→绿替换（version 0→2，web/watch-refresh.test.mjs），`browser-fallback.test.mjs` 通过，`pack-web.ps1`/`serve-reload.mjs` 已收录新模块；`.assetbundle` 打包/序列化、原生玩家 PNG 直接解码/通用异步队列接入、OS 事件 watcher（ReadDirectoryChangesW/inotify）、Android 真机、真实公网 CDN 验证 `planned`；详见 [资产加载](asset-loading.md) |
| 多场景同时加载 / 可选分区 | `partial` | 可选 `src/scene/SceneStack.wang` 附加多场景栈：可选组/启停、同步/异步加载、活动数与字节预算、稳定顺序合并、热刷新代次与超预算回滚（`tests/SceneStack.test.wang` 5/5 解释器+native，含组合场景经 `pipeline.render_scene` 确定性渲染与卸载/重载 hash 验证）；大世界分块沿用可选 `WorldStream.wang`（`tests/WorldStream.test.wang` 21/21）；Editor 多场景 UI、原生/Web 玩家多场景渲染/GPU 上传未接线 |
| 热重载（dev 路径） | `done` | 50/50 发布、**P50 5 ms / P99 7 ms**、状态逐位保留、类型不兼容拒绝并保留旧模块 |
| 发布产物热更 | `partial` | [已签名的资源更新](bundles.md)；[玩法代码替换](native-gameplay-reload.md)限开发预览，不允许发行包加载任意代码 |
| ECS / DOTS | `not-planned` | 与"好好读的帧循环"目标冲突，先不引入第二套架构 |
| 多线程渲染 | `not-planned` | 软件路径单线程；GPU 通道未通前无意义 |

| 虚拟几何 / cluster LOD（对标 Nanite 思路） | `partial` | 可选 `src/graphics/VirtualGeometry.wang`：`SelectHierarchy` 层级切分（根/父误差阈值细化、叶簇必选、父剔除跳过子树、循环/负阈值拒绝、稳定 id/hash）+ `SelectFrustum` Q16 锥体视锥剔除/宽高比（`CameraSetFrustum`）+ `BuildHierarchy(mesh,group_size,leaf_error)` 从 `TriAdd` 三角形列表自动生成叶簇/父簇/单根（连续分组、包围盒并集、三角形数求和、每层误差 +65536，16777216 三角形 / 1048576 簇上限，`index`/`children` 映射避免全表扫描，非法输入原子拒绝），`Select` 扁平兼容保留，`Render` 出图非黑；`tests/VirtualGeometry.test.wang` 7/7 解释器+native；`src/graphics/VirtualGeometryGpu.wang` 的 WGSL compute 簇剔除（workgroup 64、5 个 group 0 绑定、原子计数、`DrawIndirect` 输出），`tests/VirtualGeometryGpu.test.wang` VM/native 各 2/2；`web/virtual_geometry.mjs` 接 WebGPU compute→`drawIndexedIndirect`，`web/player.mjs` opt-in `data-virtual-geometry` overlay，`web/virtual-geometry-smoke.html` macOS M4 Chrome 实测 `ok=true`、`reference=[1]`、`count=1`、`ids=[1]`、draw `indexCount=6/instanceCount=1/firstInstance=0`、`nonBlack=504`、红/黑像素正确、error 0，`node --test web/virtual_geometry.test.mjs` 6/6；OBJ→VGSP 烘焙工具与 `VirtualGeometryBake` 测试 2/2 VM+native；完整 WebGPU Player 运行时暂存包实测加载 5 簇/3 页，`state=playing`、compute 1 次、indirect 1 次 `[0,5]`、无控制台事件；`pack-web.ps1` 的 `-VirtualGeometry` 入口已写但因 retired Web 宿主门禁未实跑；`VirtualGeometryStream.wang` 的 `VGSP` 页、`PageSource`、`FileSource`、事务式预算加载/淘汰与 `VgOcclusion`/`SelectOccluded` CPU 遮挡完成，`tests/VirtualGeometryStream.test.wang` 5/5 VM+native、`tests/VirtualGeometry.test.wang` 7/7 VM+native、严格所有权 0 违规。真实场景簇烘焙/完整 Player 包、异步文件 IO/GPU HZB、多材质和原生 Metal/Vulkan/D3D12 仍待做，详见 [VirtualGeometry](virtual-geometry.md) |
| 拖尾渲染（Trail Renderer 对标） | `partial` | `src/game/TrailRibbon.wang` 在有向中心线上挤出左右顶点、斜接限位、随寿命渐细渐隐、弧长 UV、固定容量复用、图像裁剪；旧 `Trail`/`TrailDrawInto` 轴对齐路径未改；`tests/TrailRibbon.test.wang` 9/9 + `Trail.test.wang` 7/7 VM+native；PNG 96×64 18,564 B 非黑 1016 像素确定性落盘；未接 GPU 材质/相机投影与编辑器，详见 [拖尾丝带](trail-ribbon.md) |
| 文本动画（TextAnimation 对标） | `done` | 可选 `packages/text-animation` 纯 Wang 包：打字机、波浪、抖动、淡入/淡出、弹跳、缩放、滑入、彩虹、大小写、颜色、自定义扩展；字形/单词/完成里程碑 `NextMilestone`/`MilestonesAtOrBefore`；`Component.test` 7/7、`Extended.test` 9/9 VM+native，宿主按绝对 tick 采样，详见包 README |
| 本地化 i18n 与区域字体 | `partial` | 可选 `packages/i18n`（`blackengine-i18n 0.1.0`）纯 Wang 无引擎/IO 依赖：BCP47 规范化、目录回退链、占位符转义、整数复数规则、消息包事务式校验/热更、覆盖诊断、字体描述符/区域脚本栈；`tests/I18n.test.wang` 11/11 VM+native，消费者路径依赖经 `wang package-graph`/`wang check`/`wang run` 验证；宿主文本渲染接入编辑器/Player 与真机未验证，详见 `packages/i18n/README.md` |

## C. 平台与工具链

| Unity 功能面 | 状态 | 备注 / 证据 |
|---|---|---|
| Windows x64 原生打包 | `done` | 三产物 zip 0.23 MB + SHA256；Tools MSI 支持 WiX 5/7，`tools/test-windows-msi.ps1` 本机用 WiX 7.0.1 实际编译/反编译校验 35 文件 229376 字节（假负载）；完整 `scripts/pack.ps1 -Msi` 已实出 `dist/blackengine-0.4.0-preview.1-windows-x64.msi` 40,611,568 B 并通过反编译/摘要校验；修复 Store PowerShell 别名搜索后 `tools/test-windows-msi-install.ps1 -AllowInstall` 实跑通过（2600 文件，install/repair/uninstall=0/0/0，快捷方式解析到 WindowsApps pwsh.exe，安装后 `blackengine --mode version` 返回 0.4.0-preview.1，卸载后目录/快捷方式/注册表清除）；per-user Tools 包，跨版本升级、快捷方式启动与系统级 per-machine 安装未验证 |
| 零托管运行时验收 | `done` | `scripts/verify_runtime.ps1` 解析 PE 导入表：产物仅 `kernel32` / `ws2_32` / `msvcrt`，managed=0；合成 `mscoree`/`coreclr` PE 必 FAIL |
| 场景数据格式 | `done` | 行格式 v1 + YAML v1（`SceneIoYaml.wang`，读写纯 Wang，解释器与 AOT 一致，save→load→save 字节相同） |
| 资源 GUID 与重命名/移动重构 | `partial` | `assets/**/*.meta` 侧车（UUIDv4）与 `be asset ensure/verify/resolve/refs/pin/rename/move`：重写 manifest/graph/layers/catalog/scene mesh 路径、被移动文档重基、大小写改名、引擎路径规则与回滚；资源图叶子、材质层 source、目录清单 file 与场景 `.glb` mesh 支持 `guid:<uuid>`，分别由 `read-graph.ps1`、`texture-import.mjs`、`asset-library.ps1` 与 `read-scene.ps1` 在烘焙/导入阶段解析，手动移动资产+侧车无需改图/层/清单/场景；`tools/test-asset-guid.ps1` 模板 13 资产/27 引用、迷你工程 11 引用与 39 个拒绝/回滚场景通过（模板 pin 23 refs/5 files；manifest GUID 值被 verify/project-graph 拒绝），`node --test tools/texture-import.test.mjs` 7/7 通过，`tools/test-asset-library.ps1` GUID 清单 verify/move/import 与 4 项拒绝通过（vm 2/2、native 2/0、回读 PASS）；Editor Project 面板显示/复制 GUID 并提供 F2 重命名 / Ctrl+Shift+M 移动提示经受信 CLI 执行重构，Editor 场景读取器同步解析 GUID 网格（`AssetGuid.test.wang` 4/4、`Document.test.wang` 8/8、`Browser.test.wang` 62/62、`wang check` 175 模块/3492 函数通过，前台像素/剪贴板/真实按键与可见窗口模型预览未验）；未接 Inspector 拖放/导入、manifest 内嵌 GUID、目录批移动、`.wang` 字符串与非 JSON 场景，玩家运行时不读 `.meta` |
| D3D12 真 GPU | `partial` | [原生 2D/3D 窗口、安装与回读](windows-graphics.md)，支持运行中设备丢失限次重建；未验证系统级驱动重置 |
| Vulkan (Windows) | `partial` | instance / 物理设备枚举 / 设备名 / apiVersion / 显存探测打通（RTX 2080 SUPER，7987.00 MB）；离屏 clear 回读打通；图形管线 + 三角形绘制回读 `[blocked]`：`vkCreateGraphicsPipelines` 返回 -13，颜色附件格式位与描述符/UBO/采样器待排查 |
| Vulkan (Android) | `partial` | 后端注册表 + 显式拒绝文本；缺 NDK 交叉工具链与 FFI |
| Metal (iOS) | `partial` | 同上，缺 Xcode 交叉工具链与 FFI |
| Web (wasm) | `partial` | 软件帧缓冲单帧 hash 与 native 逐位一致，**17.42 s/帧不可实时**；WebGPU 桥缺失 |
| 微信 / 抖音小游戏 | `partial` | [2D WebGPU 工程导出与本地探针](mini-games.md)，不含 IDE 发布或真机验收 |
| Switch | `not-planned` | 需 Nintendo NDA SDK，公开仓库拿不到头文件与工具链 |
| 模块定义 `.asmdef` | `planned` | D2 承诺项；`prune_modules` 已可用（可达性 BFS + 符号证据） |
| PackageManager | `partial` | 清单 / 锁 / 同名冲突 / 路径 / clone 规格在 Wang 层落地；`os.exec` 隐藏窗口真 clone（`--depth 1 --branch <tag>`）+ `rev-parse HEAD` 回写锁、缓存复用、幂等、失败清目录，本地临时仓端到端测试全绿（`tests/PackageClone.test.wang` 2 用例）；禁 submodule；与 `wang.toml` 同名即报错。依赖图 JSON：Wang 原生 `wang package-graph PATH --json [--portable] [--declarations]`，仓库包装 `tools/package-graph.ps1` / `be deps` 严格校验格式、唯一性与导入目标，`tools/test-package-graph.ps1` 25 断言通过，详见 [依赖图](package-graph.md)。缺口：`Sys.Exec` 仅解释器宿主，AOT/wasm 未派生；native `Json.Remove` 点分嵌套删除未递归；缓存到 Plugins 落盘未做。见 `docs/package-manager.md` |
| Build 面板 | `partial` | 面板与 CLI 共用 `build_plan()` / `build_run()`（`src/tools/BuildPlan.wang` + `src/editor/BuildPanel.wang`）；同参数两路径产物 SHA256 一致 `717d77c7865a331042c4cb28a3b29fd49b55cfb52b8a521bf291e6aba9c74f75`；旧面板本身不生成 web / wechat 包，独立导出分别走 `tools/player.ps1 web` 和 `tools/mini-game.ps1`，android / ios 后端 partial；真实 native 打包走默认 `wang build` / `build-bin` |
| 设备模拟器 `be-simulator` | `planned` | 本轮承诺项，独立仓库，走 PackageManager 装 |
| Agent 接口（引擎 CLI / 内置工具面 / skills） | `partial` | 引擎内置 `ToolRegistry`/`ToolExecutor` + 编辑器 18 工具（含可整组撤销的 `editor.prefab.compose`） + 确定性上下文包（`src/agent/ContextPack.wang`）+ 引擎 CLI `src/AgentCli.wang`（`tools/resources/resource/stats/call/batch/pack/wanglib`，`tools/be.ps1 agent` 包装；`wanglib` 含 `.whm` 自动装载与宿主 NativeCallout 回调）；独立 MCP server/NDJSON 传输已删除，统一走 CLI。`tests/ToolRegistry.test.wang` / `EditorTools.test.wang` / `ContextPack.test.wang` / `AgentCli.test.wang` VM + native，`scripts/test-agent.ps1` + BuildWorld `agent` 阶段；AgentCli 独立 AOT 通过；Linux x64 已实跑（AgentCli 12/12 VM+native）；macOS 上 CLI 15 项验收通过，Windows 真机复跑与常驻编辑器 socket 会话待验证。skills 走项目级 `.opencode/` |
| 分析器 / Profiler | `partial` | `benchmarks/Bench.wang` + 4 条不变式断言；帧级火焰图 `planned` |
| 热更 CDN / 差量更新 | `partial` | [分块下载、复用和回滚](bundles.md)；公网生产 CDN 未验收 |
| 托管运行时（CLR/Mono/IL2CPP 等价物） | `not-planned` | 全链路无托管运行时是硬约束；脚本层就是 Wang 本身 |

---

## 接口与迁移边界

- [ComponentRegistry](../src/core/Component.wang) 可按实体和组件类型挂载、查找、卸载。迁移脚本时需要映射 Unity 对象、生命周期和事件调用。
- 脚本、编辑器扩展和 UI 使用 Wang。不要假设可以直接执行 C# 插件、复用托管堆语义或加载 Unity 的 `.asmdef`。UI 合批结果须在相同内容和后端上测量。

## 更新纪律

每次交付后更新本表，状态必须与实机一致。出现"文档写 done、实跑不过"即为缺陷，按 bug 处理。
