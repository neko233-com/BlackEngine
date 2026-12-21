# be.platform — 平台 × 能力矩阵

> 下文记录 `src/platform` 的引擎内接口和历史探针，不是独立 Player 的支持清单。实际打包与安装见 [Player 验收](players.md)：Windows OpenGL、Android GLES、HTML WebGPU 已有独立宿主；iOS 仅导出源包。

状态口径与 `docs/interface-lock.md` §6 一致。每格只允许三种取值：

- `实测通过`：本机命令实跑通过，证据见下方验证记录。
- `未验证`：代码或桩存在，但本机无环境跑过。
- `[blocked] 原因`：被缺失的 Wang/OS 能力卡住，必须写出具体缺口。

本机事实（2026-12-10，Windows x64）：`wang targets` 实测 android / iOS / macOS 均报
`missing compiler (cross C compiler)`，只有 windows ready。Wang 已有原生 FFI：解释器经 `Host::call_extern`，AOT 经 `Ptr.Resolve` / `ptr.call`（DLL 名必须是字符串字面量）。
本机已用它真实加载 `vulkan-1.dll`。

**执行口径**：wasm 产物**只服务 web（浏览器）目标**，是实验性单帧校验路径，不可实时；
Windows / Android / iOS / Switch 的原生目标不经 wasm。微信和抖音走独立的[小游戏工程导出](mini-games.md)：在构建机把项目 Wang 编译为 JS，在小游戏 VM 内使用平台画布，不属于下表历史 FFI 探针。

## 1. 后端总览（三列证据）

| 后端 | 目标 / GPU API | 状态 | 编译需要什么 | 运行需要什么 | 本机能否实跑 |
|---|---|---|---|---|---|
| `soft` | 纯 Wang 软件光栅（Linux / Windows x64） | 实测通过 | Wang 工具链（解释器或 Cranelift native AOT） | 无厂商运行时；帧缓冲为纯 Wang 列表，PNG 由内置编码器落盘 | 实测通过：Linux VM 解释器 + native AOT 契约通过（§3.1）；Windows native 产物落 `build/shots/platform-soft.png` |

| `vulkan` | Windows / Linux / Android，Vulkan（SPIR-V） | `[partial]` FFI 真探测 + 物理设备 + 离屏 clear 回读 + **图形管线与三角形回读实测通过**（64×48，384 个非清屏像素）；描述符集 / UBO / sampler / 深度附件 / 交换链未接 | Wang CLI（FFI 已通）+ 可选 Vulkan SDK；Android 另需 NDK | 系统 `vulkan-1.dll` / `libvulkan.so`（驱动提供） | 实测通过（回读）：RTX 2080 SUPER；缺驱动时报 `graphics: Vulkan loader not found (vulkan-1.dll). Install current GPU drivers.` |
| `metal` | iOS / iPadOS / macOS，Metal（MSL） | `[blocked]` 需 FFI + macOS 设备；MSL 源可全平台生成 | Xcode `metal`（仅 iOS 路线①预编译 `metallib`；默认运行时编译则不需要） | Metal 系统框架 | **未验证（缺 macOS 设备）**：仅 MSL 源生成 + 语法自检 |
| `webgpu` | wasm32 浏览器，WebGPU（WGSL） | `[blocked]` wasm 宿主 `has_gpu=false`，GPU 桥缺失 | wasm32 目标（实验性，仅 web）+ 宿主 GPU 桥 | 浏览器 WebGPU 设备 | 未验证：GPU 路径不通；软件帧缓冲单帧可跑（Node 冒烟） |
| `wechat` / `douyin` | 小游戏 Canvas WebGPU | 独立工具 `tools/mini-game.ps1`，仅 demo2d gameplay，不含启用的粒子 | Wang、Emscripten、Node 22+、pwsh | 对应平台开发者工具或客户端 | [离线与设备验收分开](mini-games.md) |
| `switch` | Nintendo Switch (NX)，NVN / GLES | `[blocked]` 需 Nintendo NDA SDK，公开仓库拿不到头文件与工具链 | NDA SDK 头文件、库与交叉编译器 | Switch 开发机 / 主机环境 | `[blocked]` 本机不可实跑：仅接口骨架，无任何可运行表述 |

## 2. 能力矩阵

能力口径：`compute` = GPU 计算着色器；`rt_shadow` = GPU 阴影渲染目标；`window` = 真实原生窗口；
`input` = 指针/键盘/手柄输入会话。

| 后端 | 软件光栅 | GPU 渲染 | Compute | rt_shadow | 窗口 | 输入 |
|---|---|---|---|---|---|---|
| `soft` | 实测通过 | `[blocked]` 无 GPU 设备 | `[blocked]` 无 compute 通道 | `[blocked]` 阴影为 CPU 深度通道，非 GPU RT | `[blocked]` 无头面，无原生窗口 | `[blocked]` 无输入会话，poll_events 恒空 |

| `vulkan` | 未验证 | `[partial]` 离屏管线 + 三角形回读已通；描述符/UBO/交换链未接 | `[blocked]` 无 compute 管线 | `[blocked]` 深度附件未接 | `[blocked]` 缺窗口/交换链绑定 | `[blocked]` 缺输入事件绑定 |
| `metal` | 未验证（缺 macOS 设备） | `[blocked]` 缺 FFI + macOS 设备 | `[blocked]` 缺 FFI + macOS 设备 | `[blocked]` 缺 FFI + macOS 设备 | `[blocked]` 缺 FFI + 窗口绑定 | `[blocked]` 缺 FFI + 输入绑定 |
| `webgpu` | 实测通过（仅 web 目标单帧，不可实时） | `[blocked]` 缺 wasm 宿主 GPU 桥 | `[blocked]` 缺 wasm 宿主 GPU 桥 | `[blocked]` 缺 wasm 宿主 GPU 桥 | `[blocked]` 缺宿主窗口绑定 | `[blocked]` 缺宿主事件绑定 |
| `wechat` / `douyin`（独立小游戏） | 未验证 | 2D WebGPU 精灵 | 无 | 无 | 平台 Canvas | 平台触摸事件 |
| `switch` | 未验证 | `[blocked]` 缺 NDA SDK | `[blocked]` 缺 NDA SDK | `[blocked]` 缺 NDA SDK | `[blocked]` 缺 NDA SDK | `[blocked]` 缺 NDA SDK |

## 3. 验证记录（本机实跑）

### 3.1 Linux x64 VM（2026-12-19，Cranelift native AOT）

环境：Linux x64 虚拟机，`WANG_EXE=…/wang/target/release/wang`，`DISPLAY=:99.0`（llvmpipe 软件 GL），pwsh 7.5。

```powershell
# Wang 平台契约（VM 解释器 + native AOT 各跑一遍）
$w = $env:WANG_EXE
& $w test tests/PlatformBackends.test.wang -j 1
& $w test tests/PlatformBackends.test.wang --native -j 1
& $w test tests/PlatformTargets.test.wang -j 1
& $w test tests/PlatformTargets.test.wang --native -j 1
```

- `PlatformBackends`：VM `10 passed, 0 failed`；native `10 passed, 0 failed`。
- `PlatformTargets`：VM `11 passed, 0 failed`；native `11 passed, 0 failed`。
- 平台选择辅助函数干跑：`Get-BeHostPlatform=linux`、`Get-BeHostArchitecture=x64`、triple `linux-x64`；`Get-BeExecutableName blackengine` 在 Linux 返回 `blackengine`（不带 `.exe`），Windows 才补 `.exe`。

Linux 实跑通过的工具链/校验脚本（pwsh 7.5，解释器 + native 双后端）：

| 脚本 | 结果 |
|---|---|
| `tools/test-gui-lock.ps1` | v1/v2 lock 校验通过 |
| `tools/test-production-metadata.ps1` | 19 rejected，边界通过 |
| `tools/test-reload-schema.ps1` | 44 refusals，schema 指纹通过 |
| `tools/test-stage-damage-prefab.ps1` | 66 refusals，阶段隔离通过 |
| `tools/test-post-settings.ps1` | 1 missing / 6 valid / 118 rejected |
| `tools/test-project-signatures.ps1` | BEP1/BE1..5 签名与离线修复通过 |
| `tools/test-export-staging.ps1` | 本地导出守卫通过 |
| `tools/test-ui-presets.ps1` | VM 6 + native 6，帧 hash 一致 |
| `tools/test-scene-matrix.ps1 -Count 4096` | VM/native 双后端一致；native 产物名 `blackengine`（无 `.exe`） |
| `tools/test-stage-framework.ps1` | 21 rejected（未带 `-Framework`） |
| `tools/test-bundle.ps1` | 回环 TLS、续传、签名失败、离线修复、剪枝通过 |
| `tools/test-wang-gui.ps1` | gui VM 53 + native 53；hello/mesh 经 llvmpipe GL 回读，深度与 UI 遮罩断言通过；HWND 探针在 linux 按分支跳过 |
| `tools/test-vfx-render.ps1` | VM 4 + native 4 |
| `tools/test-asset-library.ps1` | VM 2 + native 2；native 产物 `blackengine-asset-library` 回读与 VM 一致 |

Linux 未验证 / 被环境卡住（不冒充通过）：

- `tools/test-export-web.ps1`、`tools/test-mini-game.ps1`：Wang C++ emitter 已退役；web/minigame 导出当前在 `tools/pack-web.ps1`、`tools/mini-game.ps1`、`web/compile-game.ps1` 前置拒绝，待迁移到 wang-embed/wanglib 宿主后复测。
- `tools/test-wave-preview.ps1`：`scripts/preview.ps1` 仍写死 `bin/blackengine.exe`（该脚本不在本次审计范围），Linux 产物无 `.exe` 后缀，未跑到浏览器预览段。
- `tools/test-audio-monitor.ps1`： staged native 构建在上游缺引擎源文件处失败，未到达本次修复的 native 二进制段；待上游补齐暂存源后复测。
- `tools/test-asset-audit.ps1`：`nested` 路径拒绝用例在上游被接受（路径越界判断差异），发生在 native 构建之前；非本次脚本改名问题。
- `tools/test-framework-project.ps1`：缺少外部 `Framework233-BlackEngine` checkout，本机无法运行。
- Windows 专用探针（本机无 Windows 实机，本轮未验证）：`test-apple-bridge.ps1`、`test-game-snapshot.ps1`、`test-code-watch.ps1`、`test-damage-game.ps1`、`test-hit-flash.ps1`、`test-live-graph.ps1`、`test-font-ui.ps1`、`test-windows-msi.ps1`、`test-windows-msi-install.ps1`、`test-windows-release.ps1`。
- macOS / iOS / Metal：无设备，全部 `未验证`。

### 3.2 Windows x64（历史记录）

```powershell
$w = "C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
& $w check src\platform\*.wang
& $w check src\DemoPlatform.wang
& $w test . -j 4
& $w build-bin src\DemoPlatform.wang --backend native --no-plugins -o build\demo-platform
.\build\demo-platform\blackengine.exe
```

- 检查：platform 层 7 个后端文件（`d3d12_bindings.wang` / `backend_windows.wang` 已随 D3D12 移除）+ demo 全部 `ok`（check 不展开 shell 通配符，需逐文件 check）。
- 测试：platform 车道 `result: 10 passed, 0 skipped, 0 failed, 10 total`；graphics 契约 `result: 15 passed, 0 skipped, 0 failed, 15 total`（含三角形回读）；引擎全量 `result: 162 passed, 0 skipped, 0 failed, 162 total`。
- native 产物：7 个后端逐一打印能力表或显式错误；`soft` 真渲染一帧并落 PNG
  （`build/shots/platform-soft.png`，PNG 签名 `137 80 78 71`）。
- 打包（`scripts/pack.ps1`，0.3.0）：hub / editor / mario 三 exe + zip，hub smoke 出帧；
  编辑器重建后 headless 跑通，落 `build/shots/editor.png`（三栏 / gizmo / Inspector / Console）。

## 4. 边界声明

- 本层不复制 Unity 概念：没有后端对象反射容器；后端选择是注册表按名字分发。
- 任何被 `[blocked]` / `[partial]` / `[planned]` 标注的后端，open 一律 `ok=false` 并带回显式错误
  文本；不存在静默降级到 `soft` 的路径。
- 软件回退若将来实现，必须单独立名为 `soft`，不得冒充 vulkan / metal / webgpu。
- 本层只读 `src/render/Pipeline.wang`（软件光栅对接点），不修改 render / core / ui 任何文件。

## 5. Win32 窗口与 Vulkan WSI（2026-12-11）

- `src\platform\WindowWin32.wang`：user32 FFI（RegisterClassW 实测 atom、DefWindowProcW、消息泵、输入翻译）+ 借用窗口回退。
- **Wang FFI 上限**：`CreateWindowExW` 有 12 个参数，FFI 只支持函数指针后最多 10 个 → 无法调用（实测两条错误文本见测试注释）。因此不伪造自有窗口：优先借控制台窗口，否则借桌面窗口（`owns=false`，绝不 `DestroyWindow` 别人的窗口）。这是 `wang` 侧可修的限制（扩展 FFI 参数上限），不是引擎设计问题。
- `src\graphics\Swapchain.wang`：`VK_KHR_win32_surface` + `vkCreateWin32SurfaceKHR` 实测 `result=0`；RTX 2080 SUPER 上 formats=5（首 B8G8R8A8_UNORM）、presentModes=5（FIFO、MAILBOX）、extent 1920x1080、minImageCount=2、max=8、5 个队列族、present 族=2、`vkGetPhysicalDeviceWin32PresentationSupportKHR`=true。
- 交换链本身（image views / present）仍待自有窗口或扩展 FFI 后接线。

### 深度附件（已修复，2026-12-11）

用可用的 validation layer（临时目录，非仓库产物）定位并修正：depth 引用指向颜色附件、`stencilStoreOp=2`、D32_SFLOAT format 写成 52、depth image LINEAR tiling、vertex buffer usage、clear color 未按 float32 写入。64×48 回读：depth ON 时两个几何配置 A/B 均为 `clear=2045 far=400 near=627 other=0`、`diff=0`；depth OFF 时 B 变 `far=852 near=175`、`diff=452`，证明 LESS 测试真遮挡。

### GPU 三角形帧（swapchain 渲染管线）

`frame_draw` 在 swapchain image 上跑完整 render pass + SPIR-V 三角形 + acquire/copy/present：GPU 覆盖 5396 px、软件光栅同三角形 5396 px、交集=并集=5396（100%），中心 BGRA `(25,204,25,204)`。修过两个真实字段错误：颜色附件 `storeOp` 必须是 `STORE(0)`，以及 `VkViewport.width/height` 是 float32（需写位型，不能写整数像素值）。
