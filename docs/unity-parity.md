# Unity 7 功能对齐矩阵

本文是**状态账本**，不是路线图宣传。每一项只有四种取值：

- `done` —— 本机实测通过，有可复跑命令与数字
- `partial` —— 部分可用，边界写在备注
- `planned` —— 未开始，不给时间承诺
- `not-planned` —— 明确不做，附原因

Windows Studio 预览的功能状态见下表。运行时和其他平台以各模块最近一次验收为准。

---

## A. 编辑器

2026-12-17 Windows Studio 预览入口为 `pwsh -NoProfile -File ./tools/be.ps1 studio`。交互和扩展边界见 [桌面操作指南](studio.md)。截图和真实窗口检查分别使用 `studio shots`、`studio smoke`。下面的状态区分了旧的离屏编辑器与新桌面宿主。

| Unity 功能面 | 状态 | 备注 / 证据 |
|---|---|---|
| Hierarchy 面板 | `done` | 实体树 + 选中高亮 + 层级嵌套/折叠展开/键鼠导航（`editor/src/Ancestry.wang`、`HierarchyRows.wang`，`HierarchyRows.test.wang` 8/8） |
| Scene 视口 | `done` | 离屏渲染 + 网格地面 + 选中描边；视角操作 `partial` |
| Inspector 面板 | `partial` | 可编辑位置、欧拉旋转、缩放、RGB 与显隐，支持输入校验和撤销 |
| Console 面板 | `done` | 日志行渲染 + 级别过滤/实时搜索/折叠/复制/详情（`editor/tests/Console.test.wang` 1/1、`ConsoleInteractions.test.wang` 7/7） |
| Project 面板 | `partial` | Studio 显示当前场景网格，尚缺完整文件浏览和资源导入 |
| 面板拖拽停靠 / 浮动 / 布局保存 | `partial` | 两套预设可拖动分隔条、保存和恢复尺寸，未接任意停靠 |
| Play / Edit 模式分离 + 回滚 | `partial` | 属性快照、历史隔离，未接游戏主循环 |
| Undo / Redo 命令栈 | `partial` | 选择、变换、颜色、显隐、增删、复制、相机挂载可逆。光照还未纳入命令栈 |
| Gizmo 拖拽 | `partial` | W/E/R 实时预览，手柄可锁定单轴。尚缺局部坐标系和多选 |
| 拖拽赋引用 | `planned` | — |
| 右键菜单 / 框选 / 多选 | `done` | 多选数据结构 + Scene 框选（replace/add/toggle/subtract）与 Workspace 接线；`Selection.test.wang` 7/7、`Marquee.test.wang` 5/5；右键菜单命令组在 Workspace 已接线 |
| Prefab / 变体 | `partial` | `scene/Prefab.wang` 嵌套 Prefab（`NestedPrefab`/`PrefabFlatten`）、逐实例 override（position/rotation/scale/albedo/visible）、模板/实例/嵌套/热重载测试均落地；`runtime/HotReload.wang` 版本快照回滚；独立 `.prefab` 变体资产与编辑器 Prefab 面板 `planned` |
| 场景视图烘焙光照 | `partial` | 内置可选 `render/AutoGi`（默认关闭，`PlayerEnableGi`/`EditorEnableGi`/`RenderSceneGi` 显式开启）：自动场景包围盒/探针、太阳+天空、阴影遮罩、漫反射反弹、昼夜、可选方向反射/cubemap、lightmap 图集打包/膨胀；Player/编辑器视口实际消费并产生可验证画面差异；纯 Wang CPU，无 GPU compute、UV2/LUV 编辑器展平、PRT、cubemap 纹理或云烘焙 |
| 编辑器扩展 API | `partial` | Wang 菜单、快捷键、Inspector 操作和可注册的窗口。Lighting 与 Material 共用输入和绘制通道。未兼容 Unity C# 插件 |

## B. 运行时

| Unity 功能面 | 状态 | 备注 / 证据 |
|---|---|---|
| 软件光栅渲染（透视/深度/剔除/方向光） | `done` | 640×360 39 ms / 320×180 13 ms，debug native |
| 阴影 | `partial` | CPU 软件路径逐片元 2×2 PCF（512 图）；GPU 深度 pass + 2×2 PCF 已与软件逐点零误差（64×64，`gpu_shadow` 4/4 双端）；大核/PCSS/真场景接线 `planned` |
| VirtualCamera / CameraBrain（对标 Cinemachine） | `partial` | 临界阻尼跟随、dead zone、优先级混合、impulse、确定性 Noise、ClearShot 可中断平滑混合、StateDrivenCamera 状态键→vcam+fallback、Timeline 时间戳 keyframe 已落地：`tests/VirtualCamera.test.wang` 16/16（解释器 + native AOT，双跑逐位一致）；Mario 接线待相机状态容器、正交主渲染接线与编辑器面板/碰撞/自由视角 `planned` |
| Component 挂载模型 | `partial` | `core/Component.wang`：接口 + 注册表 attach/replace/detach/query/tick；热重载快照可移植；编辑器 `c` 键挂载 camera 组件、移动同步、删除卸载；确定性 archetype 签名查询（`RegSignature/RegSignatures/RegArchetypeCount/Entities`）+ 持有侧强类型 getter/setter（`CameraCompFov/Priority/Follow/Pos` 等）；`Component.test.wang` 7/7 + `EditorComponents.test.wang` 3/3 VM+native；SoA 批量迭代优化未做 |
| Prefab / 运行时热更（新增、修改、换资源） | `partial` | `scene/Prefab.wang`：模板实例化 fresh id、diff add/modify/remove、asset 引用计数替换、YAML 编辑后对活实例热更（`Prefab.test.wang` 13/13 双端）；YAML `asset` 字段经 `Doc.assets` 往返并由 `PrefabFromDoc` 驱动实例化/换资源（旧 handle refs=0、新 refs=1、重复 apply 幂等）。`runtime/HotReload.wang` 另加显式 store 的运行时新增 Prefab / override / 换贴图 / 版本快照回滚 + 离屏重渲染 hash 证明（13 测试双端）：base hash=3546452412691752，rollback 逐位回到 base；OS YAML 文件监听 `[blocked]`；纯 Wang PNG 解码已由 `ImageIo.LoadPng/LoadPngImage` 提供（8-bit 非隔行 type 0/2/3/4/6，`tests/PngLoad.test.wang` 14/14 VM+native），HotReload 内部接线仍 `planned` |
| Texture compression (BC / ASTC / ETC) | `partial` | BC1 编解码（含 RGBA punchthrough 透明编码/解码与阈值、TexturePack `bc1` 烹饪/alpha mip 链，`TextureBc` 13/13 + `TexturePack` 10/10 VM+native）+ 纹理 asset 路径缓存/引用计数/运行期换图 + 软件光栅 UV 采样已落地（PNG 实拍）；运行时采样/mip 仅 level 0、软件双线性 `planned`；BC7 mode 6 编解码经外部参考解码器 + GPU 硬件解码器双校验；BC7 其余模式/ASTC 与 GPU 采样器 `planned`；ETC2 解码与 detex 参考 256 块对齐、编码器已落地并经 detex 交叉解码；ASTC 目前只到 void-extent 常量块（与 astcenc 双向验证） |
| UI framework（Canvas/锚点/图集/合批/事件/虚拟列表） | `done` | 基础控件 200 个 640×360 整屏批次 = 1；虚拟列表 native AOT 实测：10 万/100 万驻留同为 20 行，640×360 P50 1.60 / P99 2.39 ms，`scroll_to_index` 三对齐落点 0 px，整屏批次仍 = 1；宿主 RSS 未测（引擎记账留存口径） |
| Text / Text3D（点阵 + 排版） | `partial` | 内置 5×7 ASCII 32–126 点阵；`\n` 换行 / 最大宽度折行 / 左中右对齐 / 行距字距；Text3D billboard（面向相机）与固定朝向两模式，距离尺寸校正；同材质文本与其余 UI 合批，100 文本图元提交 1 次 draw call；SDF 矢量字形与真 GPU 实例化 `planned` |
| 3D 模型导入（OBJ） | `partial` | `scene/obj_load_text`：v/vn/vt、四种 f 索引写法、负索引、扇形三角化、顶点去重；6 测试（解释器 + native）。glTF 基础网格已落地；FBX/骨骼 `planned` |
| 骨骼动画 / 蒙皮 | `partial` | `src/animation/Animator.wang` 已有 bone/property 轨道、固定点 pose 混合、clip/play 状态；蒙皮网格/骨骼层级求解/GPU 线性混合蒙皮 `planned` |
| 粒子系统 | `partial` | CPU 模拟（重力/阻力/吸引子/平面碰撞/寿命与大小颜色曲线）+ SoA 零分配池 + 软件单批 billboard 提交；10 万粒子 640×360 native AOT P50 103.0 / P99 115.0 ms，池分配 0，draw call 1，160 B/粒子 ≈15.26 MB；另有 [VFX1 实例化绘制](player-particles.md)，D3D12 / WGL、Android GLES、WebGPU 世界与 Canvas，iOS Metal 仅导出待验，最多 4096 个；经典模拟器的 GPU compute 与实例化仍 `planned`，详见 `docs/particles.md` |
| Shader（Wang Shader `*.wshader` → SPIR-V / WGSL / MSL） | `partial` | 口径定案：**不兼容 HLSL，重设计自有语言 Wang Shader**（替代品不是方言）；自研 `wsc`（纯 Wang，独立仓库 `wang-shader-compiler`），SPIR-V / WGSL / MSL 三发射器，**无 DXIL/DXC 发射器**。W1 前端（词法/语法/AST/语义/注解/std140/format）在跑；W2 IR+反射 JSON / W3 SPIR-V / W4 WGSL+MSL / W5 真 GPU 联调全部 `planned`；内建 shader 预览图 `planned`。详见 `docs/shader.md` |
| 后处理（Bloom/AA/色调映射） | `partial` | CPU 软件链路：Reinhard tonemap、bloom、vignette、saturation、gamma（6 测试，解释器 + native）；`render/PostVolume.wang` 加整数定点 brightness/contrast/saturation/vignette/bloom + tonemap，7 项越界拒绝、scratch 复用、双跑 hash 稳定（10 测试双端），与 CPU 基线 avg_diff=0.1393/max_diff=1；FXAA/LUT/景深与 GPU volume 通道 `planned` |
| 相机栈 / 多相机合成 | `partial` | `render/CameraStack.wang`：1~4 条目、priority 稳定排序、视口 10000 定点、solid/none clear、离屏 target、VirtualCamera 接线、零分配 resolve（9 测试双端，双跑 hash 一致）；skybox 无采样源 `[blocked]` |
| 物理（刚体/碰撞/关节） | `partial` | 只有 AABB 与平台跳跃用的简化碰撞，无刚体求解器 |
| 音频 | `partial` | 定点 Q15 混音/总线/计量/诊断 + 纯 Wang WAV PCM 解码（8/16/24/32-bit、单/双声道、`WavDecode/WavDecodeFile/WavLoadClip`，`tests/AudioWav.test.wang` 11/11 VM+native）；mp3/ogg/FLAC/ADPCM、真实声卡采集/播放仍 `planned` |
| 输入（键鼠/触摸/手柄） | `partial` | [工程输入及各平台边界](player-gamepads.md)；Windows [本机双开](test-sync.md)支持同步输入及 3D 姿态镜像，非公网多人服务 |
| 资源管线 / AssetBundle | `partial` | 引用计数句柄（多处 acquire，计数归零才释放）+ Map 路径索引缓存 + 缺失路径显式错误不 panic + 释放后可重载；新增同步/异步请求队列、内容代次/事件与 `manager_poll` FileWatcher 热刷新（`tests/AssetManager.test.wang` 8/8 解释器+native，含同 stamp/同大小仅哈希变化）；`Texture.wang` 异步/监听换像素保持句柄（`tests/TextureAsset.test.wang` 11/11 双端）；原生 Windows WGL+D3D12 玩家真实 GPU 读回（RTX 2080 SUPER，`tools/windows/build.ps1` probe 各 117 帧，`active.betex` 热替换/非法拒绝/离线恢复/BE4，同尺寸同 mtime 原子替换靠 file ID 检测，`texture-same-size-a/b/restore`；原生玩家在 GPU 接受后接入 `AssetManager` 监听索引/事件，probe `BE6 watched=3 reloads=3 events=3`）；Web 异步 LRU 缓存/监听 `web/asset_cache.mjs`（`node --test web/asset_cache.test.mjs` 3/3）并已接入 `web/player.mjs` 的 `asset()` 取资源路径；`web/texture_runtime.mjs` 管理 latest-wins GPU 纹理上传/过期销毁/失败保留（`node --test web/texture_runtime.test.mjs` 3/3），`web/player.mjs` 更新回调与 `?watch=assets` 轮询 `base.betex` 重上传已接入；真实 headless Chromium WebGL2 与 WebGPU 像素读回验证 `base.betex` 白→绿替换（version 0→2，web/watch-refresh.test.mjs），`browser-fallback.test.mjs` 通过，`pack-web.ps1`/`serve-reload.mjs` 已收录新模块；`.assetbundle` 纯 Wang 容器 `src/assets/AssetBundle.wang`（`AbEncode/AbParse/AbRead`，与 JS BEAB 逐字节一致，`tests/AssetBundle.test.wang` 6/6 VM+native，JS runtime 解析 Wang 产物通过）；纯 Wang `ImageIo.LoadPng/LoadPngImage` 已提供 8-bit 非隔行 PNG 直接解码（type 0/2/3/4/6；内置 RGBA8 预算解码 + `PngDecode` 回退含 CRC/滤波/调色板，`tests/PngLoad.test.wang` 14/14 VM+native；16-bit/隔行/tRNS 仍不支持）；原生玩家 PNG 接线/通用异步队列接入、OS 事件 watcher（ReadDirectoryChangesW/inotify）、Android 真机、真实公网 CDN 验证 `planned`；详见 [资产加载](asset-loading.md) |
| 多场景同时加载 / 可选分区 | `partial` | 可选 `src/scene/SceneStack.wang` 附加多场景栈：可选组/启停、同步/异步加载、活动数与字节预算、稳定顺序合并、热刷新代次与超预算回滚（`tests/SceneStack.test.wang` 5/5 解释器+native，含组合场景经 `pipeline.render_scene` 确定性渲染与卸载/重载 hash 验证）；大世界分块沿用可选 `WorldStream.wang`（`tests/WorldStream.test.wang` 21/21）；Editor 多场景 UI、原生/Web 玩家多场景渲染/GPU 上传未接线 |
| 热重载（dev 路径） | `done` | 50/50 发布、**P50 5 ms / P99 7 ms**、状态逐位保留、类型不兼容拒绝并保留旧模块 |
| 发布产物热更 | `partial` | [已签名的资源更新](bundles.md)；[玩法代码替换](native-gameplay-reload.md)限开发预览，不允许发行包加载任意代码 |
| ECS / DOTS | `not-planned` | 与"好好读的帧循环"目标冲突，先不引入第二套架构 |
| 多线程渲染 | `not-planned` | 软件路径单线程；GPU 通道未通前无意义 |

| 虚拟几何 / cluster LOD（对标 Nanite 思路） | `partial` | 可选 `src/graphics/VirtualGeometry.wang`：`SelectHierarchy` 层级切分（根/父误差阈值细化、叶簇必选、父剔除跳过子树、循环/负阈值拒绝、稳定 id/hash）+ `SelectFrustum` Q16 锥体视锥剔除/宽高比（`CameraSetFrustum`），`Select` 扁平兼容保留，`Render` 出图非黑；`tests/VirtualGeometry.test.wang` 4/4 解释器+native；真 GPU cluster shader/streaming IO/遮挡剔除/多材质/真场景渲染接线 `planned`，详见 [VirtualGeometry](virtual-geometry.md) |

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
| 模块定义 `.asmdef` | `done` | D2 承诺项：库 `src/tools/Asmdef.wang`（注册/解析/validate/prune BFS+符号证据）已接入 `be asmdef validate|prune`（纯 Wang CLI `src/tools/AsmdefCli.wang`），输出 `blackengine.asmdef/1`，Linux 端到端 `tools/test-asmdef.ps1` 与 VM+native 测试全绿；不含构建系统自动 include 重写 |
| PackageManager | `partial` | 清单 / 锁 / 同名冲突 / 路径 / clone 规格在 Wang 层落地；`os.exec` 隐藏窗口真 clone（`--depth 1 --branch <tag>`）+ `rev-parse HEAD` 回写锁、缓存复用、幂等、失败清目录，本地临时仓端到端测试全绿（`tests/PackageClone.test.wang` 2 用例）；禁 submodule；与 `wang.toml` 同名即报错。缓存工作树已经 staging 原子 rename 落盘到 `Assets/Plugins/<name>`（包名/链接/类型/预算校验、`.git` 跳过、更新替换、卸载清理，`tests/PackageInstall.test.wang` 8 用例 VM+native 双过）。缺口：`Sys.Exec` 仅解释器宿主，AOT/wasm 未派生；native `Json.Remove` 点分嵌套删除未递归。见 `docs/package-manager.md` |
| Build 面板 | `partial` | 面板与 CLI 共用 `build_plan()` / `build_run()`（`src/tools/BuildPlan.wang` + `src/editor/BuildPanel.wang`）；同参数两路径产物 SHA256 一致 `717d77c7865a331042c4cb28a3b29fd49b55cfb52b8a521bf291e6aba9c74f75`；旧面板本身不生成 web / wechat 包，独立导出分别走 `tools/player.ps1 web` 和 `tools/mini-game.ps1`，android / ios 后端 partial；真实 native 打包走默认 `wang build` / `build-bin` |
| 设备模拟器 `be-simulator` | `planned` | 本轮承诺项，独立仓库，走 PackageManager 装 |
| Agent 接口（引擎 CLI / 内置工具面 / skills） | `partial` | 引擎内置 `ToolRegistry`/`ToolExecutor` + 编辑器 18 工具（含可整组撤销的 `editor.prefab.compose`） + 确定性上下文包（`src/agent/ContextPack.wang`）+ 引擎 CLI `src/AgentCli.wang`（`tools/resources/resource/stats/call/batch/pack/wanglib`，`tools/be.ps1 agent` 包装；`wanglib` 含 `.whm` 自动装载与宿主 NativeCallout 回调）；独立 MCP server/NDJSON 传输已删除，统一走 CLI。`tests/ToolRegistry.test.wang` / `EditorTools.test.wang` / `ContextPack.test.wang` / `AgentCli.test.wang` VM + native，`scripts/test-agent.ps1` + BuildWorld `agent` 阶段；AgentCli 独立 AOT 通过；Linux x64 已实跑（AgentCli 12/12 VM+native）；macOS 上 CLI 15 项验收通过，Windows 真机复跑与常驻编辑器 socket 会话待验证。skills 走项目级 `.opencode/` |
| 分析器 / Profiler | `partial` | `benchmarks/Bench.wang` + 4 条不变式断言；`PerfDebugger` 帧级折叠栈 `FlameFolded`（ops/bytes/allocs/calls）与有界 ASCII 火焰条 `FlameGraph(width 1-80,maxRows)` 确定性双跑一致（`tests/PerfDebugger.test.wang` 9/9 VM+native）；CPU/GPU 采样计时栈仍 `planned` |
| 热更 CDN / 差量更新 | `partial` | [分块下载、复用和回滚](bundles.md)；公网生产 CDN 未验收 |
| 托管运行时（CLR/Mono/IL2CPP 等价物） | `not-planned` | 全链路无托管运行时是硬约束；脚本层就是 Wang 本身 |

---

## 已知的"看起来像 Unity、实际不一样"的地方（避免误读）

1. **没有 `GameObject`/`Component` 组件模型**：实体是结构体 + 显式列表，不是挂载式组件容器。附挂组件的写法 `planned`（`Text` 作为独立控件而非组件）。
2. **没有 C# / 没有 IL2CPP**：脚本就是 Wang，AOT 走 Cranelift。
3. **没有 tracing GC**：内存是栈值 + 移动 + `rc/arc/weak` + 帧 arena。Unity 的托管堆语义不适用。
4. **UI 不是 Unity UGUI 的 API**（本引擎称 UI framework）：能力对标（Canvas/锚点/合批/事件），API 形状不同，且批次数量级更好（整屏 1 批 vs UGUI 每控件一次 draw）。
5. **编辑器不是 Unity 的扩展模型**：没有 `EditorWindow` 反射发现；扩展靠 `.asmdef` + 包。

## 更新纪律

每次交付后更新本表，状态必须与实机一致。出现"文档写 done、实跑不过"即为缺陷，按 bug 处理。
