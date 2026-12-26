# BlackEngine

BlackEngine 是用 Wang 开发的 2D / 3D 引擎和原生编辑器。引擎、编辑器、制作管理工具、离线模板和共享包在同一仓库维护。

## BlackEngine 0.4.3

[下载 Apple Silicon 桌面 Full 包](https://github.com/neko233-com/BlackEngine/releases/download/v0.4.3/BlackEngine-0.4.3-macos-arm64.zip) · [校验文件](https://github.com/neko233-com/BlackEngine/releases/download/v0.4.3/SHA256SUMS) · [发行页](https://github.com/neko233-com/BlackEngine/releases/tag/v0.4.3)

解压后保留目录结构。原生编辑器位于 `bootstrap/macos-arm64/bin/Editor`，随包附带 Wang、GUI、模型工具、Agent CLI 和下载器。首次创建的 Demo3D 在用户目录中，后续启动复用同一工程。此版使用本地临时签名，未经 Apple 开发者签名或公证，受管设备可能限制启动。Windows 与 Linux 本轮未发布二进制包。

使用 pwsh 7.7+ 的开发者可在解压目录运行下列命令。

```powershell
$be = './tools/be.ps1'
$start = & $be editor startup-check | ConvertFrom-Json
& $be editor inspect $start.project agent
& $be editor inspect $start.project scene --query a --limit 2
& $be agent tools
```

[编辑已有工程](docs/agent-cli.md)时先定位节点、预览差异。使用 `--edits` 可在一次保存中更新最多 64 个节点。用 `--expect` 核对原始版本，`--expect-next` 核对预览后准备写入的完整文件。

[新建 2D / 3D 工程与升级提示](docs/frame-api.md)介绍共用的 Session 帧接口。Full 版可以在无 Git 的环境检查 GLB 和 MMD、预览 Git 依赖、构建并核验 WBC 玩法清单。旧工程不会被自动改写，旧 WValue 导出器不能消费新帧接口。[桌面验收记录](docs/desktop-distribution.md)列出离线运行条件、模型检查和未验证的平台。

- [PMX、PMD、VMD 与贴图导入](docs/mmd-models.md) · [可选库目录与锁预览](docs/optional-packages.md) · [Player 模块裁切与热更预检](docs/player-modules.md) · [Unity 6 及以上生态对照](docs/unity-parity.md)

- [3D demo 默认 HD、4K 分段渲染与截图](docs/display-profile.md)

- [Starfall 八张动态手牌与 HD / 4K 实测](https://github.com/neko233-com/BlackEngine-template-CardBattle/tree/2c8350df535f5445fa69399bd26a35dc0acbf071/examples/HandWindow) · [出牌动画](https://github.com/neko233-com/BlackEngine-template-CardBattle/blob/2c8350df535f5445fa69399bd26a35dc0acbf071/examples/HandWindow/Starfall.webp) · [离屏回放](https://github.com/neko233-com/BlackEngine-template-CardBattle/blob/2c8350df535f5445fa69399bd26a35dc0acbf071/Hand.md) · [镜头与采样对照](examples/card-lighting/README.md) · [Agent 拼装 Prefab](docs/agent-cli.md#拼装-prefab)
- [战后领牌与四个可选库](examples/optional-gameplay/README.md) · [Steam 桌面客户端](docs/steam-sdk.md) · [跨仓开发目标](openspec/changes/engine-ecosystem-goal/tasks.md)
- [官方 Agent Skills 模块（默认启用）](docs/agent-skills.md)：22 个官方引擎技能 + FlyPet3D/BlackEngine 推荐技能 + 美术/音频规范；一键导入 `.agents/skills` / `.opencode/skills` 等宿主，`skills-lock.json` 自动更新；[vbuilder 默认技能与自动拉取](docs/vbuilder-skill.md)（内置快照随包，在线导入自动拉取 `../vbuilder`）

- [编辑器实测与生产差距](docs/editor-production.md) · [全部未勾选事项](docs/production-backlog.md) · [本机草稿恢复](editor/docs/document-history.md)
- 官方可选库包括 [Text Animation Component](packages/text-animation/README.md)、[视频播放](packages/video/README.md)、[相机小地图与自定义图片遮罩](packages/image-view/README.md) 和[区域审核资源](docs/asset-audit.md)。

- [blackengine-PM 排期和交付](pm/README.md) · [Agent 按需查询](pm/docs/query.md) · [改版与多模型协作](pm/docs/collaboration.md) · [玩家构建隔离](docs/production-metadata.md)
- [3D 空间中的 2D 界面](docs/world-canvas.md) · [画布设计器](docs/canvas-assets.md) · [硬件合批](docs/gpu-ui.md) · [策划验收与回放](docs/canvas-testing.md) · [原生输入和离线验收](docs/native-input.md) · [项目编辑器停靠回放](editor/docs/layout-replay.md) · [电影镜头轨](docs/cinematic.md) · [Web 边玩边下](docs/play-while-downloading.md)

- [快速同步与增量验证](docs/fast-dev.md) · [生产目标与验收进度](openspec/changes/engine-production-workflows/tasks.md) · [对象池与跨帧回收](docs/frame-anim-pool.md#跨帧回调和复用安全) · [业务模块开关](docs/business-modules.md) · [游戏表格与热重载](docs/business-data.md) · [事件总线](docs/business-events.md)
- [Spine 4.3 动画模块](docs/Spine.md) · [Spine 4.3 GPU 蒙皮](docs/spine-gpu.md) · [多路音频与分轨混音](docs/audio-duplex.md) · [Windows 宿主](docs/windows-duplex.md) · [Web 宿主](docs/web-duplex.md)
- [语音房间与按键讲话](docs/voice-controls.md) · [多人语音缓冲](docs/voice-queue.md) · [WAV 波形和试听](docs/audio-waveform.md) · [Inspector 音频剪辑](editor/docs/audio-inspector.md)
- [F9 项目面板](editor/docs/panel-manifest.md) · [设计器及临界尺寸验收](editor/docs/panel-designer.md#agent-验收) · [分区主题和圆角](editor/docs/responsive-theme.md) · [2D/3D 主题验收](editor/docs/responsive-theme.md#验证) · [二维网格](editor/docs/grid.md)
- [补间、缓动与链式时间线](docs/tween.md) · [动画、OBJ、材质预览与 Headless 诊断](docs/creation-workflows.md) · [2.5D 混合渲染](docs/billboards.md) · [世界分块预算](docs/world-streaming.md)
- [创建 2D 和 3D 工程](docs/projects.md) · [原生工作区和 GUI 扩展](docs/unified-editor.md) · [项目工具栏](editor/docs/toolbar.md)
- [Windows 原生联机双开](docs/test-sync.md)：按需启动回环 WebSocket 服务，支持 2D/3D 帧同步、项目自定义双人控制和 3D 姿态镜像，不写入独立玩家存档。
- [可信工程的 Wang 代码热更](docs/native-gameplay-reload.md)：Windows 开发预览可监听保存并在当前局替换玩法；WebGPU 开发页手动选择本地模块。发行包不带此入口。
- [粒子检查器与各端打包](docs/player-particles.md)：按逻辑帧发射，3D 使用场景深度，也可切换 Canvas；2D 固定 Canvas。
- [2D/3D 帧预算](docs/frame-budget.md)：一条命令在 Windows、MuMu 与 Edge 顺序采样，查看尾延迟、内存和 GPU 证据。
- [项目身份与独立安装](docs/project-identity.md)：两个游戏可在 Windows、MuMu 并存。升级一款保留另一款的安装和缓存；Web 支持同源缓存分离。
- [按应用签名热更](docs/project-signed-updates.md)：五种更新签名绑定应用 ID，即使误用同一把密钥也会拒绝其他游戏的资源。内置[本地热更/CDN 服务器](docs/hot-server.md)可通过 `tools/be.ps1 serve` 快速联调热更、HTTPS、CORS/缓存与小游戏 `remote/` 资源。
- [运行中调整倍率与配色](docs/live-game-settings.md)：在 Game 检查器保存或用 Agent 做局部修改；同一游戏进程保留进度。只改倍率无需重新下载资源块。
- [GPU 实战：从项目源码到安装包](docs/project-gameplay.md)：Hub 新建 [2D 生存竞技场](docs/sprite-gameplay.md) 或 3D 浮空遗迹，Wang 驱动移动、拾取与得分，能在游戏运行中替换关卡资源。Windows、MuMu、Edge 已验证；iOS 仅导出源码。
- [项目手柄改键](docs/player-gamepads.md)：可选 `gamepad.settings.json` 为 18 个输入槽指定动作、组合或禁用。不改键盘和触控，重新构建后生效。
- [静态 GLB 模型](docs/static-models.md)：从模板创建模型工程，预览并热换网格；玩家直接上传烘焙后的三角形，不在运行时解析 GLB。
- [图标与分辨率](docs/creator.md) · [PSD 转预制体](docs/psd.md) · [Wang Inspector 扩展](docs/inspector-library.md)
- 引擎逻辑与场景使用 Wang；平台宿主单独负责窗口、图形 API、输入、资源验证和签名。原生构建在临时目录生成 AOT 翻译单元。
- 渲染：Windows Player 使用桌面 OpenGL 3.3；Android 与 Web 项目 Player 使用 WebGPU / WebGL2 renderer，Android 由离线 WebView 承载；iOS 导出 Metal 工程源包。另有软件光栅、Vulkan 实验路径与 [Windows D3D12 原生打包与静态场景回读](docs/windows-graphics.md)。
- UI 框架提供画布、锚点、布局组、图集、命中检测和事件。相邻且图集、混合方式兼容的控件、文字和粒子共用一批。Station 示例在 Windows OpenGL 上实测 1 次绘制。[Signal](examples/preview/Signal.canvas) 保存了五个发射器，支持按稳定 UID 选择、逐帧预览和 [PM 像素验收](docs/canvas-testing.md)。
- 平台：Windows x64 MSI；Android 离线 WebView APK 在 macOS BlueStacks Air 验证（[路径与边界](docs/android-webview-player.md)）；iOS 已导出源码，C 接口仅在 Windows 测过，不等于可安装 IPA。
- 热更：[具名资源组](docs/asset-graph.md)支持共享依赖、增量烘焙、按组选块和整组预览。[BE4 签名发布](docs/bundles.md)支持断点恢复、灰度和高版本回滚。[行为表](docs/player-behavior.md)支持输入、定时切换和热更时保留活动状态。还可独立更新颜色、场景、贴图与音效库；不热替换任意代码。

## 开发目标与验收

优先保障创作者的日常编辑和预览，再为 Agent 提供同一套操作的 Headless 入口。先保证结果和证据，再优化上下文消耗。使用以下命令汇总引擎与编辑器的 OpenSpec 任务。输出按来源分组，保留同名专项，跳过归档。勾选状态仅代表计划记录。生产验收还需查看对应设备、输入、构建、回放和性能数据。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 goals
pwsh -NoProfile -File ./tools/be.ps1 goals json
pwsh -NoProfile -File ./tools/be.ps1 goals pending
```

## Windows 桌面编辑器

[Windows 工具发行](docs/windows-release.md) 默认选择免安装 ZIP，MSI 默认关闭。运行 `pwsh -NoProfile -File ./tools/be.ps1 pack plan` 只查看计划，验证无需打包或安装。解压后的工具和已安装的工具都由 `studio.ps1` 启动。游戏 Player 的发行配置单独管理。

### 开箱示例与游戏库

| 入口 | 可复用内容 |
| --- | --- |
| [Wang 游戏资源库](docs/asset-library.md) | 代码、图片和音效随库维护，按组导入，校验 SHA-256 并复用已有文件。 |
| [blackengine-asset Manager](docs/asset-manager.md) | YooAsset 3.0.7 风格清单/版本/依赖/下载/缓存/参考计数管理器，以及微信小游戏智能分包与边玩边下规划。 |
| [glTF/GLB 资产导入校验](docs/gltf-import.md) | Vendored 官方 `wang-gltf` v0.3.0：`be asset gltf` / `GltfInspect` 校验 glTF/GLB、外部 buffer 与 `.meta` 侧车，三平台交叉一致。 |
| [官方 Wang 库](docs/official-libraries.md) | Vendored `wang-lz4` / `wang-protobuf` / `wang-crypto` / `wang-mongo` / `wang-tiled` / `wang-obj` / `wang-gltf` / `wang-aseprite`；LZ4 离线 CLI 与三平台交叉回归。 |
| [UI 预设](docs/ui-presets.md) | 可缩放小地图、标记筛选与命中、生命和能量条、稀疏背包与物品拆分。 |
| [2D Shader](docs/shader2d.md) | Windows WGL 图集绘制、描边、受击闪色、溶解、乘色和透明度。 |

配置下方开发环境后，运行 `pwsh -NoProfile -File ./tools/preview-field-guide.ps1 -Interactive` 可在临时工程中体验三个库组合的岛屿图鉴。

### 开发环境

从源码构建时，使用 pwsh 7.7+ 和同级 `../wang/target/release/` 下的当前 Wang 编译器。首次使用或缺少 GUI 缓存时，从仓库根目录运行 `pwsh -NoProfile -File tools/prepare-gui.ps1`，准备 [编辑器锁文件](editor/wang.lock) 指定的 wang-gui 源码和编辑器字体。日常构建只核验本地缓存。运行 `pwsh -NoProfile -File ./tools/be.ps1 build-all` 联合编译，再运行 `pwsh -NoProfile -File ./tools/be.ps1 editor` 选择工程。开发检查无需安装。详见[工作区指南](docs/unified-editor.md)。

## Player 构建（pwsh 7.7+）

默认场景 [assets/player.scene.json](assets/player.scene.json)。改一个节点只需编辑一行；顶点缓冲不入库。可选 `-Texture` 接受[文本调色板](assets/player.texture.json)、RGB/RGBA PNG 或[分层材质表](docs/material-layers.md)；`-Audio` 接受[音效清单](assets/player.audio.json)或 PCM16 WAV。仅素材导入需要 Node 22.15+。[构建、热更和验证](docs/players.md) 包含工具链、原生边界与复验命令。

```powershell
pwsh -NoProfile -File tools/read-graph.ps1 assets/behavior.graph.json -Inspect
pwsh -NoProfile -File tools/read-scene.ps1 assets/behavior.scene.json -StateId 20
pwsh -NoProfile -File tools/player.ps1 windows -Graph assets/behavior.graph.json -VerifyInstall
pwsh -NoProfile -File tools/player.ps1 android -Graph assets/behavior.graph.json -VerifyInstall
pwsh -NoProfile -File tools/player.ps1 web -Graph assets/behavior.graph.json
pwsh -NoProfile -File tools/player.ps1 ios -Graph assets/behavior.graph.json
pwsh -NoProfile -File tools/live-graph.ps1 -Graph assets/behavior.graph.json -Launch
```

在预览窗口按空格使方块停转并抬高。修改 `assets/behavior.scene.json` 中状态 20 的 `lift`，保存即可看到变化；按 `2` 让它反转两秒。只想换贴图时看[双层示例](docs/material-layers.md)。

## 本地命令（全本地，无 CI）

```powershell
pwsh -NoProfile -File ./tools/be.ps1 studio
pwsh -NoProfile -File ./tools/be.ps1 sandbox admin
pwsh -NoProfile -File ./tools/be.ps1 sandbox shots
pwsh -NoProfile -File ./tools/be.ps1 editor smoke
pwsh -NoProfile -File ./tools/be.ps1 maintain
pwsh -NoProfile -File ./tools/be.ps1 status
pwsh -NoProfile -File ./tools/be.ps1 test object_pool frame_anim:frame_pool
pwsh -NoProfile -File ./tools/be.ps1 pack
pwsh -NoProfile -File ./tools/be.ps1 ci plan --target macos-arm64
pwsh -NoProfile -File ./tools/be.ps1 remote serve
pwsh -NoProfile -File ./tools/be.ps1 update check
```

编辑器启动后默认开放内网远程构建服务（密码 `root`，可在 `.be/remote-build.json` 修改），无编辑器时通过 `be ci` 走同一份 CI 打包契约；详见[远程构建与 CI/CD](docs/remote-build.md)和[显式自更新/回滚](docs/self-update.md)。可选 SDK 宏门控与 TapTap 小游戏见[SDK 宏系统](docs/sdk-macros.md)、[TapTap 小游戏](docs/taptap-minigame.md)，开黑语音 AOT 核心见[TeamVoice](docs/team-voice.md)。

使用 [Layout 文件](editor/docs/layout-groups.md#跨项目使用同一套工作区)共享当前工作区，保留个人快照。用 `pwsh -NoProfile -File ./tools/be.ps1 cui layout FILE.bel matrix` 在隔离的 2D 与 3D 工程检查布局，查看[逐帧证据和复验方法](editor/docs/layout-replay.md#复用关键帧布局)。

旧版 GDI 工作台保留在 `sandbox` 命令下，F1 和 F2 切换工作台与后台布局。生产编辑器入口为 `editor` 或 `studio`。
通过 `WANG_EXE` 指定 Wang CLI，或从相邻 `../wang/target/debug`、`release` 和 PATH 发现。

## 关联独立仓库（Unity UPM 风格可选包）

第三方 SDK 与开黑语音不是引擎内置源码，而是同级目录的独立 Git 仓库；BlackEngine 只保留宏定义（[`src/tools/SdkMacros.wang`](src/tools/SdkMacros.wang)）、暂存门控与仓库清单（[`tools/sdk-repos.json`](tools/sdk-repos.json)）。启用宏才暂存/编译/打包对应包；禁用包不进任何产物。引擎构建不会隐式下载仓库。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 sdk list
pwsh -NoProfile -File ./tools/be.ps1 sdk status
pwsh -NoProfile -File ./tools/be.ps1 sdk ensure all          # 仅在显式需要时 git clone
pwsh -NoProfile -File ./tools/be.ps1 sdk ensure SDK_TAPTAP   # 单个包
```

| 宏 | 兄弟目录 | 官方仓库 |
| --- | --- | --- |
| `SDK_ALIPAY` | `../BlackEngine-SDK-AliPay` | `https://github.com/neko233-com/BlackEngine-SDK-AliPay.git` |
| `SDK_GOOGLE_PLAY` | `../BlackEngine-SDK-GooglePlay` | `https://github.com/neko233-com/BlackEngine-SDK-GooglePlay.git` |
| `SDK_IOS` | `../BlackEngine-SDK-iOS` | `https://github.com/neko233-com/BlackEngine-SDK-iOS.git` |
| `SDK_MINIGAME_WX` | `../SDK-MiniGame-WX`（包名 `SDK-MiniGame-WX`） | `https://github.com/neko233-com/SDK-MiniGame-WX.git` |
| `SDK_PHONE_LOGIN` | `../BlackEngine-SDK-PhoneLogin` | `https://github.com/neko233-com/BlackEngine-SDK-PhoneLogin.git` |
| `SDK_TAPTAP` | `../BlackEngine-SDK-TapTap` | `https://github.com/neko233-com/BlackEngine-SDK-TapTap.git` |
| `SDK_TEAMVOICE` | `../BlackEngine-TeamVoice` | `https://github.com/neko233-com/BlackEngine-TeamVoice.git` |
| `SDK_TENCENT` | `../BlackEngine-SDK-Tencent` | `https://github.com/neko233-com/BlackEngine-SDK-Tencent.git` |

详见[可选 SDK 宏系统](docs/sdk-macros.md)、[TapTap 小游戏](docs/taptap-minigame.md)与[TeamVoice](docs/team-voice.md)。语言编译器按 `Get-Wang` 解析（安装版 / `WANG_EXE` / `../wang/target/release`），官方 Wang 库由 `be libraries` 从当前编译器位置解析，不假设固定兄弟路径；独立 GUI 库 `../wang-gui` 按标签/锁文件解析。

## 可选游戏 / 平台框架包

按需在工程的 `wang.toml` 声明路径依赖，默认引擎、模板与玩家构建不强制引入：

| 包 | 用途 | 验证 |
|---|---|---|
| `packages/BlackEngine-DialogueManager` | 对白管理器框架（`blackengine.dialogue/1`、打字机、自动/跳过、条件选项、变量/flags/seen、本地化说话人、快照、Story233/Dialog 桥接） | `tools/test-dialogue-manager.ps1` 15 VM + 15 native |
| `packages/BlackEngine-XR` | XR 确定性 Q16 会话/锚点/平面/命中测试/双眼视图与 `xr/1` 宿主信封契约（无 FFI） | `tools/test-xr.ps1` 17 VM + 17 native（AR/VR/MR 能力档位）；设备未验 |

详见 [DialogueManager](docs/dialogue-manager.md)、[XR](docs/xr.md)。

## 引擎内部后端矩阵（不等于上方独立 Player 宿主）

每格只有三种取值：`实测通过` / `未验证` / `[blocked] 原因`。

| 平台 | 图形后端 | 状态 | 编译需要 | 运行需要 |
|---|---|---|---|---|
| Windows x64 | 软件光栅（`soft`） | **实测通过** | Wang CLI（Cranelift，无 MSVC） | 无外部运行时 |
| Windows x64 | [D3D12 可选](docs/windows-graphics.md) | `[partial]` 原生 EXE/MSI、DXGI 窗口、2D/3D、资源热更及离屏回读；运行中设备移除可限次重建，未测系统级驱动重置 | Wang CLI、MSVC、Windows SDK FXC、WiX 5 | D3D12 硬件 FL 12_0 |
| Windows x64 | Vulkan 离屏验证 | `[partial]` 透视场景、UBO、纹理、独立深度与 UI 探针回读通过；场景深度遮挡和 Vulkan 窗口呈现未接。安装版 Player 默认使用 WGL | Wang CLI | 系统 `vulkan-1.dll` + 驱动 |
| Android | Vulkan | `[blocked]` 该后端未集成 NDK Vulkan 呈现；项目 APK 当前走离线 WebView 的 WebGPU / WebGL2 路径 | Wang CLI + Android SDK | Android WebView |
| iOS | Metal | `[blocked]` 无 Xcode 交叉工具链 + 无 FFI；MSL 源可跨平台生成，`metallib` 必须 macOS + Xcode | `wsc` + Xcode `metal`（仅 macOS） | Metal 系统框架 |
| Web (wasm32) | 软件帧缓冲 | 实测通过（**仅 web 目标单帧校验**；实验性、不可实时）：320×180 端到端 17.42 s，帧 hash 与 native 逐位一致 | wasm 目标（仅 web） | 浏览器 / Node |
| Web (wasm32) | WebGPU | `[blocked]` wasm 宿主无 GPU 桥（`platform_open` 显式返回 `has_gpu=false`） | `wsc`（产 WGSL，可离线） | 浏览器 WebGPU |
| 微信 / 抖音小游戏 | Canvas WebGPU（必需） | [导出 demo2d 工程](docs/mini-games.md)；本地宿主探针通过，IDE 和真机另验 | Wang、Emscripten、Node 22+ | 对应平台小游戏 VM |
| Switch (NX) | NVN | `[blocked]` 需 Nintendo NDA SDK，公开仓库拿不到头文件与工具链 | — | — |

> Windows / Android / iOS 玩家不走 Wasm。浏览器 WebGPU 玩家与小游戏使用不同宿主；小游戏在构建机生成 JavaScript，发布目录不带 Wasm 模块。

"零依赖"口径：**运行时不依赖厂商运行时/SDK**（不是"不需要工具链"）。`soft` 后端产物是单个 exe，不依赖 MSVC 运行库、不依赖引擎源码目录。

### 编译期需要什么 / 运行期需要什么

| 环节 | 编译期（构建机） | 运行期（产物） |
|---|---|---|
| 引擎本体（`soft` 后端） | Wang CLI（Cranelift native AOT，**不需要 MSVC**） | **无**：单个 exe，不依赖 MSVC 运行库 / 引擎源码目录 / CLR / JVM / Node |
| Shader 编译（主链） | `wsc` —— 自研 **Wang Shader**（`*.wshader`）编译器，纯 Wang 实现，独立仓库 `wang-shader-compiler`，**零外部 shader 编译器**；不是 HLSL 方言 | **无**：产物内嵌 SPIR-V / WGSL 文本 / MSL 源 |
| Shader 编译（iOS `metallib`，可选） | Xcode `metal`（仅 macOS）；默认走运行时 `newLibraryWithSource`，则不需要 | **无**：产物内嵌 SPIR-V / WGSL 文本 / MSL 源 |
| GPU 后端（Vulkan / Metal） | Wang CLI + 平台 SDK（可选 Vulkan SDK / NDK / Xcode） | 系统图形 DLL / 驱动（非托管运行时） |

> 边界重复一次：**运行期零托管运行时依赖**这条不因 Shader 工具链而破例。Shader 工具只在构建机出现；产物里没有编译器、没有解释器、没有运行时。


## 能力状态（与代码一一对应）

| 模块 | 能力 | 状态 |
|---|---|---|
| `core/bmath` | Vec2/3/4、Mat4 列主序、透视/正交/look_at/TRS、Euler Z-Y-X | `[implemented]` |
| `core/scene` | Transform/Mesh/Material/Light/Camera/Scene、程序化 cube/plane/pyramid | `[implemented]` |
| `core/image` | RGB8 + float64 深度帧缓冲、rect fill、alpha blend、帧指纹 | `[implemented]` |
| `core/png` | PNG 编码（stored DEFLATE、纯 Wang CRC32/Adler32，无全局状态） | `[implemented]` |
| `render/raster` | 重心坐标光栅、1/z 深度、背面剔除、视口/包围盒裁剪 | `[implemented]` |
| `render/shade` | Lambert + ambient、按亮度缩放 packed RGB | `[implemented]` |
| `render/shadow` | 正交光空间深度 pass + 单纹素采样 | `[implemented]`；PCF/软阴影 `[planned]` |
| `render/pipeline` | `render_scene` + RenderStats（三角/像素/ms） | `[implemented]` |
| `ui/*` | 5x7 点阵字体 + 烘焙字形图集、脏标记合批、锚点布局、射线事件、控件集、虚拟列表 | `[implemented]`；整屏总批次 = 1（含文字）；虚拟列表 `VirtualList.wang`（行复用池 + 可见区裁剪）；clip 矩形 `[planned]` |
| `core/component` | 可挂载 Component 模型（接口 + 注册表） | `[implemented]` 核心：attach/replace/detach/query/tick、热重载快照；编辑器已接线（8 测试，解释器 + native） |
| `camera/*` | VirtualCamera + CameraBrain（对标 Cinemachine） | `[implemented]` 核心：阻尼跟随、dead zone、优先级混合、impulse（6 测试，解释器 + native）；正交输出字段已带 |
| `editor/scene_io_yaml` | YAML 场景读写（纯 Wang 读写器） | `[implemented]`：4 测试，解释器 + native；不依赖 builtin yaml（AOT 版本是扁平最小解析器） |
| `platform/*` | 单接口 + 7 后端注册表，未实现显式报错 | `soft` `[implemented]`，其余见矩阵 |
| `editor/*` | Unity 式五区布局、Hierarchy/Inspector/视口/Console、场景存读 | `[implemented]`；Inspector 只读、gizmo 拖拽、Play 模拟 `[planned]` |
| `game/*` | 3D 平台跳跃样例（物理、金币、胜负、跟随相机、HUD） | 见 `docs/lane-notes/game.md` |
| 热更插件宿主 | `.wanglib` 装载 + 字段级迁移 | `[planned]`（语言侧已具备） |

## AI 分组创作工具（纯 Editor，不进运行时包）

内置 2D / VFX / 音频创作模块与纯 Editor 素材库，按 [`tools/plugin-tags.csv`](tools/plugin-tags.csv) 的 `AI` 标签分组搜索；大型 3D 建模委派给 `vbuilder` 或用户自建 Blender MCP，可选安装涉及 GitHub 时由 [`tools/github-mirror.ps1`](tools/github-mirror.ps1) 多通道测速加速。

| 工具 | 入口 | 内置素材 / 边界 |
|---|---|---|
| VFX Studio | `tools/vfx-studio.ps1`、`src/editor/VfxStudio.wang` | `editor/vfx-assets/` 96 张确定性贴图 + 12 预设；`vfx_world_{module}_{unique}.prefab` / `vfx_ui_{module}_{unique}.prefab`，导出烘焙到工程 `assets/vfx/textures/` |
| Pixel Studio | `tools/pixel-studio.ps1`、`src/editor/PixelStudio.wang` | `editor/pixel-assets/` 8 调色板 + 8 笔刷 + 样例精灵 |
| Atlas Studio（TexturePacker 级） | `tools/atlas-studio.ps1`、`src/editor/AtlasStudio.wang` | `editor/atlas-assets/` 内置样例；shelf/maxrects-bssf、多页/POT/旋转/去重/挤出、帧动画合成与拆解、TexturePacker Hash/Array 元数据、DC 静态图集优化 |
| Terrain Studio | `tools/terrain-studio.ps1`、`src/editor/TerrainStudio.wang` | `editor/terrain-assets/` 8 组高度场/混合图；Q16 高度场、笔刷塑形、侵蚀、非模型 3D 地形 |
| Audio Studio | `tools/audio-studio.ps1`、`src/editor/AudioStudio.wang` | `editor/audio-assets/` 24 条确定性 PCM16 WAV 配方 |
| DCC / MCP 适配器 | `tools/dcc-blender.ps1`、`tools/mcp-adapters.ps1` | `BlackEngine-DCC-Blender`、`BlackEngine-MCP-Tripo`、`BlackEngine-MCP-Suno`；无凭据、无静默降级 |

五个创作工具已接入 Editor GUI 可停靠面板（`src/editor/AuthoringWindow.wang`，`Window/` 菜单与 `f4`–`f8` 快捷键，命令 id 26–30，owner 5）；`tools/test-authoring-dock.ps1` 验证停靠、派发与控件动作（19 VM + 19 native）。

详见 [VFX Studio](docs/vfx-studio.md)、[Pixel Studio](docs/pixel-studio.md)、[Atlas Studio](docs/atlas-studio.md)、[Terrain Studio](docs/terrain-studio.md)、[Audio Studio](docs/audio-studio.md)、[DCC/MCP](docs/dcc-mcp-adapters.md)、[CSV 插件标签](docs/plugin-tags.md) 与 [GitHub 镜像](docs/github-mirror.md)。

## 实测数字（Windows x64, debug native AOT，可复跑）

| 项目 | 数字 | 复跑命令 |
|---|---|---|
| hub 640×360 一帧 | 43 ms（62 三角 / 46 绘制 / 140452 像素） | `.\build\be\blackengine.exe bench` |
| hub 320×180 一帧 | 16 ms | 同上 |
| cube 场景 640×360 | 24–27 ms（逐片元阴影 + 2×2 PCF） | `.\tools\be.ps1 render` |
| cube 场景 320×180 | 12 ms | 同上 |
| PNG 编码 640×360 | 270 ms（stored DEFLATE，为验证而生） | `.\scripts\bench.ps1` |
| UI framework 整屏 200 控件 640×360 | **5 ms，总批次 = 1**（几何 + 字形同一批） | 同下 |
| UI framework 整屏 200 控件 320×180 | **3 ms，总批次 = 1** | 同上 |
| 1000 控件布局 | 0.09 ms（5000 控件 0.49 ms，线性无 O(n²)） | `.\scripts\bench.ps1` |
| 编辑器整帧 | 59 ms 首帧 / 42 ms 复用帧 | `.\build\editor\blackengine.exe` |
| 马里奥 240 帧 | 6/6 金币、`status=win`、双跑 hash 逐位相同 | `.\build\mario\blackengine.exe --frames 240` |
| Web 目标 wasm 320×180 单帧（实验性） | 17.42 s（引擎内 setup 1849 ms + raster 3287 ms），hash 与 native 一致 | `node src\web\web_smoke.mjs build\wasm` |
| native AOT vs 解释器 | ~300 M ops/s vs ~0.33 M ops/s（约 900×） | — |

不变式断言（`.\scripts\bench.ps1` 会打印 PASS/FAIL）：几何批次恒为 1、5000 控件布局 < 6×1000、同场景双渲染 hash 相等、复用帧 hash 相等。全 PASS。

> 以上全部是 **debug** 构建。release 构建（Cranelift 优化级别更高）尚未测，数字应显著更好，但未经实测故不写入。


## 目录

```
src/core/      数学、场景数据、帧缓冲、PNG
src/camera/    虚拟相机 + CameraBrain（对标 Cinemachine）
src/render/    光栅、着色、阴影、管线、后端注册表
src/ui/        字体、图集、合批、事件、Canvas、控件
src/platform/  跨平台抽象 + 7 个后端（1 个能跑，6 个显式拒绝）
src/editor/    编辑器外壳 + 场景存读 + 无头运行器 + AI 创作工具（VFX/像素/音频）
editor/       原生编辑器 + 纯 Editor 内置素材库（vfx-assets/pixel-assets/audio-assets）
src/game/      3D 平台跳跃样例
src/main.wang  hub 入口（平台矩阵 + 确定性帧）
tools/be.ps1   本地 CLI（build/test/render/pack/shots/status）
scripts/       build / test / pack / ppm2png
docs/          interface-lock（并行契约）、platforms、web、lane-notes
```

## 与 Wang 的关系

BlackEngine 是独立 Git 仓库，被 Wang 以 `git + tag` 依赖消费，**不做** wang 主仓库的 submodule。需要 Wang 0.1.x 的 Cranelift native AOT。

本轮为跑通引擎，向 Wang 提了 8 处真实修复（AOT math 浮点族、`List.join`、大字符串拼接、`Sys.FsSeek`、跨模块结构体类型解析、`Os.Args()` 在 AOT 下丢参、watch 真实 mtime、AOT 全局状态不持久化），细节见各 `docs/lane-notes/*.md`。

## 设计约束

1. 每帧不新建大对象：帧缓冲预分配、跨帧复用。
2. 确定性：模拟是 `(state, dt)` 纯函数，同场景两次渲染 `frame_hash` 逐位相同。
3. 后端不静默降级：不支持就 `throw` 明确错误文本。
4. 宿主边界窄：OS/GPU 只经 `extern`/host 桥，核心不引入窗口/GPU 依赖。
