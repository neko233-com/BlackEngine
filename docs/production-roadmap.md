# BlackEngine 生产落地路线（长期）

使用当前 Wang Release 编译器。Windows、macOS 和 Linux 分别原生构建与验收。先通过受影响的无窗口检查，再做必要的 GPU 验证。历史 Kiri 记录仅作参考。

## Unity 6 核心功能验收

以 Unity 6 的核心编辑器和引擎工作流为基准。服务、商店、XR、专有平台另列。验收围绕 BlackEngine 的实际项目、原生 Editor 和对应 Player。参考 [Unity 6 手册](https://docs.unity.com/en-us/engine/6000.0/manual) 和 [构建流程](https://docs.unity.com/en-us/engine/6000.6/manual/building-and-publishing/building-introduction)。

| 工作流 | 验收内容 |
|---|---|
| 场景与编辑 | 场景列表、打开及保存、层级、Inspector、组件、Prefab、撤销、Scene 与 Game 操作 |
| 资产与包 | 素材导入和设置、引用与 GUID、依赖追踪、增量重导入、包解析和更新 |
| 构建与调试 | 按目标保存 Build Profile、场景选择、开发与发行构建、CLI、Console、Profiler、帧捕获 |
| 停播预览 | Spine、FBX、特效和 Canvas 显式启停，拖动时间轴、检查姿势，当前工程逻辑保持停止 |
| 运行时 | 2D/3D 渲染及材质、相机与后处理、动画、物理、音频、输入、UI、资源加载与场景切换 |
| 原生图形 | Windows Editor D3D12，macOS Editor 和 Player Metal，Linux 和 Android Vulkan |

公开桌面发行验收包含原生 Windows x64 的 ZIP 和 MSI，以及 Apple Silicon 上构建的 macOS arm64 ZIP。图形验证按实际平台和后端记录。

正式后端、帧槽和 GPU 诊断工具遵循[原生渲染架构](graphics-backends.md#桌面与移动端的共同架构)。停播预览、Editor 整窗、Player 硬件呈现和发行成品分别验收。

## 已落地（本轮截至 2026-12-25）

| 能力 | 核心 | 证据 |
|---|---|---|
| BEM3 32 位/分块场景 + 纯 Wang 解码 | `src/core/SceneFormat.wang`、`src/tools/ConvertBem3.wang` | `tools/test-scene-format.ps1` 3/3 VM+native+web，65537 三角形 |
| 四档性能 + 子系统桥接 | `src/render/PerformanceProfile.wang`、`QualityBridge.wang`、`Player.wang`、`Editor.wang` | `tools/test-shader-graph.ps1` 14/14，PlayerQuality/EditorQuality 2/2 VM+native |
| 3D VSM clipmap / 缓存脏页重绘 / 掩码 | `src/render/VirtualShadowMap.wang`、`web/virtual_shadow_map_3d.mjs`、`web/player.mjs` | `web/virtual_shadow_map_3d.test.mjs` 2/2，正式包 `vsmResident=4`，硬件阴影读回 |
| ShaderGraph 编译 + 布局 + CPU 预览 + PBR + 交互 GUI + 实时 GPU 预览 + Editor 纹理绑定/3D 视口/保存重载 | `packages/BlackEngine-ShaderGraph`、`src/editor/ShaderGraphPanel.wang`、`src/editor/Editor.wang` | 14/14 + EditorShaderGraph 1/1 VM+native，Chrome WebGPU GUI 编辑/拖拽/PBR 读回，Kiri Wine 帧哈希一致 |
| VirtualGeometry 层级/流式/烘焙/剔除 + 可见性缓冲 + tile 掩码反馈 + 实时簇 | `src/graphics/VirtualGeometry*.wang`、`web/virtual_geometry.mjs`、`web/visibility_buffer.mjs`、`web/live_clusters.mjs` | `web/virtual_geometry.test.mjs` 8/8，硬件 `occupiedTiles=13, nonBackgroundPixels=189` |
| BVH 加速计算光追 GI + 时域去噪 | `src/render/RayTracingAccel.wang`、`web/rt_accel.mjs`、`web/rt_probe.wgsl`、`web/temporal_gi.wgsl`、`web/player.mjs` | `tests/RayTracingAccel` 2/2 VM+native，`web/verify-rt-gi.mjs` 11 BVH 节点 / 256 探针，raw Δ0.111→时域 Δ0.00696–0.02261 |
| 签名 BE4 `BPQ1` 实时档位热更 | `tools/publish-bundle.ps1`、`web/bundle.mjs`、`web/updates.mjs`、`web/player.mjs` | `tools/test-live-quality-channel.ps1` ok |
| wang-embed Web `-Game` ABI（BE-GAME/1） | `web/compile-game.ps1`、`web/gameplay.mjs`、`src/game/GameProtocol.wang`、`web/examples/GameDemo.wang` | `tools/test-web-game-abi.ps1` ok；Chrome 硬件 KeyW 输入分数 1→2 |
| 微信/抖音小游戏 wang-embed ABI + 多后端策略 + Metal 桥 | `tools/mini-game.ps1`、`web/compile-game.ps1`、`minigame/package-gameplay.mjs`、`backend_policy.js`、`metal.js` | `tools/test-mini-game.ps1` WeChat/Douyin 全链路 + 22 拒绝；minigame 单测 81/81 |
| 原生宿主 BEM3 解码 + 原生 GPU 内核发射 | `tools/android/UpdateManifest.java`、`tools/ios/Bem3.swift`、`tools/windows/emit-host.ps1`、`src/render/NativeGpuKernels.wang` | `tools/test-m3-native.ps1`：Wang/Java/Swift/Windows C++ Wine 四端 BE2/BEM3 一致，MSL/GLSL450/HLSL6 1/1 VM+native + Kiri Wine |
| 原生 SDK 编译 + iOS/Android 模拟器运行 | `src/tools/NativeGpuKernelTool.wang`、`tools/test-simulator-acceptance.ps1`、`tools/ios/tests/bem3/main.swift` | Xcode `metal` 3/3 + metallib 15367 B，glslang/spirv-val 3/3，本地 DXC 2/3，iOS Simulator + Android emulator BEM3 均 `fixtures=32 big=65537` |
| Windows Kiri 模拟验证 | `tools/cross-windows.ps1 -UseHostWang`、`scripts/verify-kiri.ps1` | `kiri-windows-verify.json` 36/36 passed |
| AI 分组创作工具（VFX / 像素 / TexturePacker 级图集 / 3D 地形 / 音频 / DCC-MCP / CSV 标签 / GitHub 镜像） | `src/editor/{Vfx*,PixelStudio,AudioStudio,AtlasStudio,TerrainStudio,AuthoringWindow}.wang`、`editor/*-assets/`、`tools/*-studio.ps1`、`tools/github-mirror.ps1`、`tools/plugin-tags.csv` | `test-vfx-studio` 5+5 VM/native + 96 贴图/12 预设、`test-atlas-studio` 21+21、`test-terrain-studio` 10+10、`test-pixel-studio` 10+10、`test-audio-studio` 10+10、`test-authoring-dock` 19+19、`test-dcc-mcp` 33/33（含本地自改副本）、`test-github-mirror` 21/21、`test-plugin-tags` 20/20（418 行、137 包、AI 9 项；第三方实服验证不属引擎门槛） |
| 可选游戏 / 平台框架包 | `packages/BlackEngine-DialogueManager`、`packages/BlackEngine-XR` | DialogueManager 当前核心11×3与独立桥接候选4×3；旧15+15为历史记录；`test-xr` 17+17（AR/VR/MR 能力档位）；XR 设备与原生桥未验 |

## 里程碑

- **M1 格式与工具链（已收敛）**：BEM3、wang-bundle/1、`pack-web.ps1`、Kiri Windows 模拟、严格所有权。
- **M2 WebGPU 生产渲染（已收敛）**：VSM + compute GI + 可见性缓冲 + 掩码反馈 + 实时簇 + PBR G-buffer + `-Game` wang-embed ABI。
- **M3 原生宿主 BEM3 与图形后端（SDK 编译与模拟器已验，真机待验）**：Java/Swift/Windows C++ 宿主 BEM3 四端一致，Swift 与共享 C++ 解码已在 iOS Simulator / Android emulator 实跑；`NativeGpuKernels.wang` 的 MSL 3/3 + metallib、GLSL450/SPIR-V 3/3、HLSL6/DXIL 2/3 已由真实编译器验证；本地 arm64 DXC 对 `Texture2D.Load` 崩溃、硬件 RT BLAS/TLAS 与原生真机读回仍未完成。
- **M4 编辑器生产化（核心功能已接线）**：`ShaderGraphPanel.wang` + `EditorShaderGraph*` 已含 GUI/PBR/CPU 预览、纹理绑定、UV 球 3D 材质视口、文档保存重载；VM/native 2/2、Kiri Windows 通过；工作集增长修复与整窗压测仍未完成。
- **M5 小游戏与移动端（代码收敛，真机待验）**：`tools/mini-game.ps1` 已迁至 wang-embed ABI（BE-GAME/1 + BE-SPRITES/1），WeChat iOS `metal→webgpu→webgl2` / Android `webgpu→webgl2` / Douyin `webgpu` 策略接入运行时，direct Metal 桥适配已实现；待微信 iOS/Android 与抖音真机读回、BE4 签名热更各端验收。
- **M6 正式验收（待设备）**：Windows 真机 D3D12/WGL、macOS Metal、iOS/Android/微信真机、性能预算与帧稳定性；仅实测平台记账，未测写「未验证」。

## 每轮增量验收口径

1. 选范围：`be impact` + 直接依赖，纯文档只查差异。
2. 先 Headless：按改动范围选 Wang VM/native 严格所有权、Node 单测和 PowerShell 门禁。
3. 后硬件：仅在相关 Headless 全绿且确有画面变化时跑 Chrome `apple metal-3` 最小关键帧与像素读回；保留 PNG 与 console 日志。
4. 不重复跑已通过且输入未变的套件；不把导出包当真机；不把 Kiri 模拟当 Windows 真机图形验收。

### 两级 BLAS/TLAS（软件 bvh2，2026-12-25）

Q16 纯 Wang `src/render/RtSceneAccel.wang` 与 WebGPU `web/rt_accel.mjs` + `web/rt_scene.wgsl` 落地两级加速：每网格 BLAS、实例变换/掩码 TLAS、TLAS→BLAS 遍历与显式能力探测；请求 `hardware` 在无原生驱动绑定时明确报错，不静默降级。验证：`tests/RtSceneAccel.test.wang` 3/3 VM+native、`tests/RayTracingAccel.test.wang` 2/2 VM+native、`web/rt_scene.test.mjs` 1/1、`web/verify-rt-scene.mjs` Apple metal-3 实跑 `{"ok":true,"tlasNodes":1,"blases":2,"instances":2,"means":[0.60143,0.59279,0.57876],"deltas":[0.01403,0.03102]}`、Kiri Windows Wine `kiri-rt-scene-ok nodes=3 hits=196608,131072,262144`。Metal/Vulkan/D3D12 原生硬件 BLAS/TLAS 驱动绑定仍未实现。

### 原生 Metal 硬件 BLAS/TLAS（2026-12-26）

`tools/ios/RtAccel.swift` 绑定真实 Metal `MTLAccelerationStructure` BLAS/TLAS 构建器；`tools/test-simulator-acceptance.ps1` 现包含 `tools/ios/test-metal-rt.ps1`：`Apple M4 blases=2 instances=3 triangles=2` 实跑通过，iOS Simulator 因 `supportsRaytracing=false` 显式报告能力不足。BPQ1 四档呈现缩放已接入 iOS `Renderer.applyQuality`（画布倍率/帧率）与 Android `PlayerActivity.applyQuality`（GL 绘制分辨率），失败回滚；Vulkan/D3D12 硬件 BLAS/TLAS 绑定、Metal 绑定接入 iOS GI 着色器与真机逐帧读回仍未完成。

### 硬件 RT 与 WGL 长跑的能力缺口实测（2026-12-26）

- **Metal GI 着色器集成受阻**：本机 Xcode Metal 编译器 `32023.928` 的 `metal_raytracing` 头文件提供 `raytracing::acceleration_structure<instancing>`，但无 `ray_query` / `traceRay` 内建；`BEMetalRtScene` 已能构建真实 BLAS/TLAS（`Apple M4 blases=2 instances=3 triangles=2`），尚无法在该工具链上以计算着色器查询加速结构。
- **Vulkan RT 受阻**：本机 MoltenVK 1.4.370 `vulkaninfo --summary` 不暴露 `VK_KHR_acceleration_structure`，无可执行 RT 设备。
- **D3D12 RT 受阻**：Kiri Windows MinGW `d3d12.h` 不含 `D3D12_BUILD_RAYTRACING_ACCELERATION_STRUCTURE_DESC` / `D3D12_RAYTRACING_TIER_1_0` / `BuildRaytracingAccelerationStructure`；需要 Windows SDK 10.0.17763+ 与真实 D3D12 RT GPU。
- **WGL 长跑工作集**：`tools/measure-players.ps1` 显式要求 Windows + `-MuMu`；macOS 宿主无 WGL/Windows GPU，真实长跑曲线未测。现有替代证据为 `EditorLabelCache` 2/2 VM+native 与 Kiri Wine 10 帧 `hits=135 misses=15`。
- **WebGL2 粒子修复**：`web/webgl2.mjs` `particleVertex` 第二个三角形顶点原为退化组合，改为与 `web/particles.mjs` 一致的六角形序列；临时安装 `playwright-core` + chromium-headless-shell 后 `node --test web/*.test.mjs` 78/78 通过，`tools/test-mini-game.ps1` rejected=22。

### Android 原生打包与本机验收

Android 构建使用 Wang Embed 和 Vulkan 1.0。macOS 的本机验收使用 BlueStacks Air，Windows 可用 MuMu 或 BlueStacks。Windows 与 Apple 宿主按各自日志记录验证。参见[构建模块及验收](android-player.md)。
