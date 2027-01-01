# BlackEngine

BlackEngine 是以 Wang 编写的 2D/3D 游戏引擎、原生编辑器和工具链。引擎自有模块与库在本仓库中维护；GUI、通用 Wang 包和第三方依赖按各自锁文件解析。

## 打开工程

启动编辑器后，从项目中心选择最近的工程，或新建 2D / 3D 工程。打开已有工程时，可以选择目录、`project.toml` 或 `blackengine.project.json`。失效的记录自动清理，暂时断开的外置卷会保留。打开工程不会运行项目脚本。

在 **工具 → 版本控制** 查看工作区与暂存区差异，提交已暂存文件或处理冲突。Git 是首个原生版本控制提供方。详见[工程入口](docs/projects.md)和[版本控制](docs/unified-editor.md#项目版本控制)。

历史源码预览曾提供 Windows x64 MSI 和 Apple Silicon DMG 的构建入口，以及 [PowerShell 和 sh 安装脚本](docs/install.md)。这些 Full 安装器并不属于当前 0.5.0 Headless/NodeProof 验收范围；下面分别列出实际已发布的范围。

## Release

[BlackEngine 0.5.0](https://github.com/neko233-com/BlackEngine/releases/tag/v0.5.0) 已发布限定范围的官方 Wang 1.0.11（CWANG=0）构建，源码提交 `bbf0a044d79efae27a9ee8a3a1170c95be8c83d3`。不提供 Full 编辑器/安装器、Windows、移动端或物理浏览器/GPU/设备验收。

| 已验收范围 | ZIP 下载 | 大小 | 校验 |
| --- | --- | ---: | --- |
| macOS ARM64 软件渲染 CLI | [ZIP](https://github.com/neko233-com/BlackEngine/releases/download/v0.5.0/blackengine-0.5.0-macos-arm64-Headless.zip) | 0.235 MB | [SHA256SUMS](https://github.com/neko233-com/BlackEngine/releases/download/v0.5.0/SHA256SUMS-macos-arm64-Headless.txt) · [receipt](https://github.com/neko233-com/BlackEngine/releases/download/v0.5.0/blackengine-release-target-macos-arm64-Headless.json) |
| Linux x64 软件渲染 CLI | [ZIP](https://github.com/neko233-com/BlackEngine/releases/download/v0.5.0/blackengine-0.5.0-linux-x64-Headless.zip) | 0.396 MB | [SHA256SUMS](https://github.com/neko233-com/BlackEngine/releases/download/v0.5.0/SHA256SUMS-linux-x64-Headless.txt) · [receipt](https://github.com/neko233-com/BlackEngine/releases/download/v0.5.0/blackengine-release-target-linux-x64-Headless.json) |
| Web Dungeon2D Node/Wasm 实际玩法验证 | [ZIP](https://github.com/neko233-com/BlackEngine/releases/download/v0.5.0/blackengine-0.5.0-web-dungeon2d-NodeProof.zip) | 1.503 MB | [SHA256SUMS](https://github.com/neko233-com/BlackEngine/releases/download/v0.5.0/SHA256SUMS-web-dungeon2d-NodeProof.txt) · [receipt](https://github.com/neko233-com/BlackEngine/releases/download/v0.5.0/blackengine-release-web-dungeon2d-NodeProof.json) |

Headless 为纯软件渲染/CLI；NodeProof 为确定性玩法回放验证，并非可直接上架的浏览器或小游戏发行包。每个范围独立校验，详见 [0.5.0 发布范围](docs/headless-release.md)。旧版 0.4.13 Full 仍为全局 Latest，原 Windows/macOS Full 下载和校验值不变。

### 历史 Full 桌面版 0.4.13

[BlackEngine 0.4.13 Full](https://github.com/neko233-com/BlackEngine/releases/tag/v0.4.13) 提供 Windows x64 和 Apple Silicon 桌面版。下表按下载文件大小计，1 MB 为 1,000,000 字节。

| 平台 | 下载 | 大小 |
| --- | --- | ---: |
| Windows x64 | [MSI 安装包](https://github.com/neko233-com/BlackEngine/releases/download/v0.4.13/blackengine-0.4.13-windows-x64-Full.msi) | 20.9 MB |
| Windows x64 | [ZIP 免安装版](https://github.com/neko233-com/BlackEngine/releases/download/v0.4.13/blackengine-0.4.13-windows-x64-Full.zip) | 26.0 MB |
| macOS arm64 | [ZIP](https://github.com/neko233-com/BlackEngine/releases/download/v0.4.13/blackengine-0.4.13-macos-arm64-Full.zip) | 24.3 MB |

[BlackEngine-Spine2D](https://github.com/neko233-com/BlackEngine-Spine2D) 独立维护骨骼动画库和测试。Full 包含锁定的库源码，支持离线导入。[从游戏代码控制 Spine 角色](docs/Spine.md)。

进入项目后选择「资源 → 项目 Studio」，或运行 `./be editor inspect ./MyGame studio` 查看七种配方。[使用图标、GIF、光标与 MP4](docs/agent-cli.md#项目图片光标和视频)。

下载后请核对 [SHA256SUMS.txt](https://github.com/neko233-com/BlackEngine/releases/download/v0.4.13/SHA256SUMS.txt)。版本改动见 [CHANGELOG.md](CHANGELOG.md)。

## 安装 Full 和平台组件

以下说明只适用于既有 Full 桌面编辑器发行包，不适用于 0.5.0 Headless 或 NodeProof。Editor 内置 wang-gui 和一套字体。独立下载工具链的安装包在首次启动时准备 Wang，内置版直接使用随包工具链。「文件 → 下载中心」可并行安装、重装或卸载 BE 管理的组件。项目维护、桌面、Web、Android、iOS 和特效导出直接使用原生 Wang，无需 PowerShell。参见[下载中心](docs/desktop-distribution.md#下载中心)及[离线镜像](docs/bootstrap.md)。

0.4.13 按主机平台下载并校验 [Wang 1.0.9](https://github.com/neko233-com/wang-mig/releases/tag/v1.0.9)。编译器、示例和目标平台组件会另外占用磁盘空间。Android、iOS 的运行库可在需要导出时单独安装。系统 SDK 和签名要求见[平台说明](docs/desktop-distribution.md#下载中心)。

```sh
./be download list
./be template init demo3d ../MyGame
./be check ../MyGame
./be build ../MyGame
./be download install web
./be player web ../MyGame
```

## 用示例新建项目

首次启动停留在项目中心。选择“新建项目”可以离线创建空白 2D 或 3D 场景。游戏 Demo 按需下载，也可从 Git 仓库或 HTTPS ZIP [初始化工程](docs/projects.md)。

```sh
./be template list
./be template init demo3d ../MyGame
./be template init --http https://codeload.github.com/neko233-com/BlackEngine-demo-ios/zip/bd5fa91990b142ccbabe673a0056678d935942a9 ../MyIsland
```

## 游戏硬件

[BlackEngine Hardware](packages/BlackEngine-Hardware/README.md) 提供 Wang 手柄状态、按键边沿、可调摇杆死区、动作映射和震动优先级。可选桌面原生宿主提供 Apple Silicon 的 GameController/CoreBluetooth/IOHID、Linux x64 的 evdev/hidraw/BlueZ，以及 Windows x64 的 XInput/HID/Bluetooth GATT；支持明确选择的 USB CDC 串口及软件流。通过 `be hardware build-apple|build-linux|build-windows build/NEW_DIR` 独立构建，设备写入默认关闭。Linux/Windows ARM64 宿主尚未提供，物理设备尚未验收。Web 宿主继续支持标准手柄与用户主动选择的 GATT 外设。

## AI 游戏开发评测

[BlackEngine-Agent-Bench](https://github.com/neko233-com/BlackEngine-Agent-Bench) 提供 16 道 Wang 编程题，覆盖场景、玩法、动画、碰撞、UI、粒子特效、编辑器操作和分帧调度等能力。每题 4 个检查点，按实际运行结果计分。源码 CLI 从显式指定的可信目录启动评测。

独立的[项目赛道](https://github.com/neko233-com/BlackEngine-Agent-Bench#游戏项目赛道)提供密库逃生、限时运输、双路中继、守塔，以及图形化的潮汐邮局（2D）和云端熔炉（3D）共六个工程。每个工程有 8 个检查点，需要协同修改场景、玩法和状态显示。用 `projects prepare trial` 生成起始工程，或用 `projects demo solved` 试玩参考解。用 `projects capture solved` 导出图形工程的全高清回放帧。

在引擎根目录运行下列命令。当前可用全局 Wang 1.1.0 启动 `tools/be.wang`，将 `WANG_EXE` 指向引擎锁定的官方 Wang 1.0.11，以下示例使用 macOS 托管安装路径。

```sh
git clone https://github.com/neko233-com/BlackEngine-Agent-Bench ../BlackEngine-Agent-Bench
# 首次使用且缺少 Spine2D 时，按当前 wang.lock 安装
CWANG=0 wang get --install Spine2D --commit fbeee70e64f100e0ebd3ac1917fb471a1c5a6bc0
export WANG_EXE="$HOME/.local/share/wang/versions/v1.0.11/wang"
CWANG=0 wang run tools/be.wang -- agent-bench ../BlackEngine-Agent-Bench list
CWANG=0 wang run tools/be.wang -- agent-bench ../BlackEngine-Agent-Bench projects verify vm
CWANG=0 wang run tools/be.wang -- agent-bench ../BlackEngine-Agent-Bench table
CWANG=0 wang run tools/be.wang -- agent-bench ../BlackEngine-Agent-Bench verify vm
CWANG=0 wang run tools/be.wang -- agent-bench ../BlackEngine-Agent-Bench verify native
```

`table` 显示[公开榜单](https://github.com/neko233-com/BlackEngine-Agent-Bench#排行榜)，`verify` 运行参考答案。先用 `prepare` 创建答题目录，再用 `generate` 调用本机模型，或用 `restore` 恢复公开的可执行答卷。审查后用 `score` 评分。外部提交应在隔离环境中运行。见[参评流程](https://github.com/neko233-com/BlackEngine-Agent-Bench#参评流程)。

## 开发

首次贡献请读 [PR 规范与验证指南](CONTRIBUTING.md)。在 BE 主窗口使用 [BuildConfig 构建流水线和 CDN 管理](editor/README.md#buildconfig-构建流水线)。

用 [PM 工作台](editor/README.md#pm-工作台与设计参考图)安排功能和美术交付。项目 `PM/` 与 `assets/` 同级，`assets/` 下以 `_` 开头的文件或目录可预览且不入包。

源码命令由 [Wang 入口](tools/be.wang) 执行。先将最新全局 Wang 加入 PATH，在仓库根目录运行。Windows 使用 `wang.exe`。

```sh
wang run tools/be.wang -- dev
wang run tools/be.wang -- prepare-gui
wang run tools/be.wang -- gui check
wang run tools/be.wang -- editor build
wang run tools/be.wang -- impact src/tools/ModulePolicy.wang
wang run tools/be.wang -- test module_policy
wang run tools/be.wang -- build
```

源码开发使用与本仓库 `wang-toolchain.toml` 声明一致、经官方目标摘要核验的 [Wang 1.0.11](https://github.com/neko233-com/wang-mig/releases/tag/v1.0.11)。Full 编辑器仍待重新验收，现有 GUI 锁定 [v0.7.0](https://github.com/neko233-com/wang-gui/releases/tag/v0.7.0) 不代表当前通过。显式设置 `WANG_EXE` 时，路径无效会报错。运行 `build/source-editor/BlackEngine-Editor`（Windows 加 `.exe`）启动项目中心。全局工具链变更后，重新执行 `editor build`，以更新编译器和宿主库的摘要。

打包默认使用[已发布的编译器锁](editor/wang-release.json)。`--bundled-wang` 将摘要匹配的编译器和宿主库一起装入包内。仅预览版可改用[锁定的源码快照](tools/source/wang-main.lock)，包内会标明来源和提交。

```sh
wang run tools/be.wang -- self-test
wang run tools/be.wang -- unit ProjectHub ProjectLocator RecentProjects Vcs
wang run tools/be.wang -- pack --bundled-wang --out dist/local-preview
```

[增量开发](docs/fast-dev.md)和[桌面制包](docs/desktop-distribution.md)使用以上入口。Windows x64 生成 ZIP 和 MSI，Apple Silicon 生成 ZIP 和 DMG。旧版专用脚本尚在迁移，直接执行剩余的 `.ps1` 仍需要相应解释器。

## 引擎

### SIMD 与兼容模式

资源解压和蒙皮纹理上传默认自动检测 CPU。小端 x64 使用 SSE2，小端 arm64 使用 NEON。未报告对应能力的宿主和 WebAssembly 使用标量路径。开启选项不会强制执行平台不支持的指令。

运行 `be simd` 查看当前进程的选择。源码目录中使用 `wang run tools/be.wang -- simd`。需要关闭时，在启动编辑器或游戏前设置环境变量。

| 环境 | 关闭 | 恢复自动检测 |
| --- | --- | --- |
| PowerShell | `$env:BLACKENGINE_SIMD='off'` | `$env:BLACKENGINE_SIMD='auto'` |
| sh | `export BLACKENGINE_SIMD=off` | `export BLACKENGINE_SIMD=auto` |

引擎也遵循 `WANG_SIMD=off`。两个变量中任一个关闭，都会使用标量路径。此开关控制引擎的可选加速，不会改写用户代码中显式调用的 `Simd.*` 运算。

[Logger 和 DebugConsole](docs/engine-log.md) 的开关保存在项目的 `logger.settings.json`。默认开启 info、warn、error，关闭 debug 和调试窗口。要在测试包中查看日志，启用 `DebugConsole` 后重新打包。四个日志级别可分别开关。

- Entity、Component、Scene、Prefab、Canvas、输入、渲染和物理都位于 BlackEngine 仓库的源码模块中。
- 物理使用确定性固定 tick；渲染与模拟解耦。
- 内置游戏库位于 `packages/`；业务产品和第三方模块按需作为外部依赖。
- [Wwise 音频接入](docs/sdk-macros.md#wwise) 使用独立兄弟仓库 `BlackEngine-Wwise`。通过 `be sdk list SDK_WWISE` 查询，默认关闭。引擎不附带 Wwise SDK 和音库。
- Editor、示例和可选包共用一个 `wang-gui` 精确提交。`be update-gui` 仅尝试官方稳定 Release，先检查标签、提交、语法和所有权，通过后再验证消费工程。无法兼容时保留原锁。

## 原生 Hybrid 开发包

FlyPet3D 的 BEH1 开发包使用 AOT 编译初始业务和引擎，随包 Wang VM 解释执行更新后的业务。其他项目需自行接入原生宿主和签名更新流程。普通模板没有预装这套适配器。

更新包 `active.beh` 的签名绑定应用、平台、基包和递增版本。业务和资源一起验证，在登录或大厅切换。原生宿主、插件和 ABI 改动需更新基包。Mac 已验证同进程生效及重启恢复。移动端已交叉构建并在 Mac 验证签名包执行，尚未真机验收。

## FlyPet3D 离线首包与热更实测

下表记录纯 AOT 原生构建与微信导出，不含 Hybrid 的 `-Hot` 流程。Apple M4 本地打包，各取三轮中位数。首包从空的项目输出目录构建，工具链已就绪。增量同时修改 Wang 默认伙伴和登录徽标。计时从启动 PowerShell 到命令退出，不含安装、上传、下载、设备启动或审核。微信沿用上一轮实测。

| 工程与操作 | 首包 | 热更或增量 | 计时终点 |
|---|---:|---:|---|
| 团结 tuanjie-project-sf，项目方提供的约数 | 10 分钟 | 2 分钟 | 原构建流程，未在此机复测 |
| FlyPet3D · macOS Metal | 10.15 秒 | **1.85 秒** | 完整 App 与天空编辑器，增量为本地业务模块和登录包 |
| FlyPet3D · iOS Metal | 9.34 秒 | **1.82 秒** | 未签名 arm64 App，增量含业务框架 |
| FlyPet3D · Android Vulkan | 8.88 秒 | **1.56 秒** | 调试签名 APK，增量含原生库和资源切片索引 |
| FlyPet3D · 微信旧流程 | 8.88 秒 | 8.63 秒 | 上次记录，增量仍全量编译渲染器、烘焙并跑回归 |
| FlyPet3D · 微信增量，含完整回归 | 7.02 秒 | 3.82 秒 | 首包与热更均跑无窗口及两组宿主测试 |
| FlyPet3D · 微信日常打包 | 7.02 秒 | **2.36 秒** | 首包仍跑完整回归，热更校验变更文件、基包和差异叠加后的摘要 |

### 原生增量明细

| 平台 | 与基包相同 | 只改徽标 | 只改业务 | 同时改两项 | 重复打同一增量 | 两项改动含重新组装 |
|---|---:|---:|---:|---:|---:|---:|
| macOS | 0.92 秒 | 1.70 秒 | 1.54 秒 | 1.85 秒 | 1.01 秒 | — |
| iOS | 0.87 秒 | 1.69 秒 | 1.63 秒 | 1.82 秒 | 0.93 秒 | 1.90 秒 |
| Android | 0.81 秒 | 1.49 秒 | 1.53 秒 | 1.56 秒 | 0.84 秒 | 2.74 秒 |

首包运行 `tools/build-player.ps1 -Target <平台>`，包括 Mac 宿主的 1540 帧无窗口检查。增量运行 `tools/publish-bundle.ps1 -Project . -Target <平台> -Delta`。重复打包复用上一批经校验的两项结果。最后一列用 `-Delta -Repack` 从基包重新生成两项改动并组装完整应用，含 Android APK 对齐、签名与验签。iOS 仍需签名，移动端原生业务随应用更新。两端只做交叉构建和产物检查。

测试期间有其他编译任务运行。三轮中，macOS 首包 8.60–23.17 秒、增量 1.78–1.96 秒，iOS 首包 8.39–14.10 秒、增量 1.77–1.95 秒，Android 首包 8.51–9.01 秒、增量 1.53–1.79 秒。

另测三轮 Mac `-Play`，从回车到生成签名更新的中位数为 1.72 秒，到同进程生效为 1.82 秒。变更共 559,218 字节。旧流程分别需要 14.01 秒和 14.18 秒。

### Mac 原来为什么需要 14 秒

旧热更内部计时 13.57 秒，AOT 编译和检查占 9.53 秒，资源烘焙占 3.73 秒，分包等剩余步骤约 0.30 秒。旧首包的 41.80 秒含 Godot 数据对照，其中原生构建为 24.07 秒。上表单独计原生构建，额外对照另跑。首次编译优化版 Wang 目标文件工具实测 70.68 秒，后续共用，未计入首包。

现在用 Release 版目标文件工具，复用校验过的测试宿主、平台着色器和未变分包。业务编译与徽标烘焙并行，只有登录包需要重新编码，另外 13 个直接复用。四条航线的地图几何和体积云已有预处理数据。首包也并行编译与烘焙，Mac 主程序和天空编辑器共享结果。

### 微信小游戏增量明细

旧流程在导出完整工程后才提取差异，即使只改一张图也会重编渲染器、烘焙其他资源并多次解压四条航线。现在先按基包摘要匹配本地输入记录，再决定要运行哪些任务。未改的 Wasm 宿主、着色器和压缩切片直接复用。改动 Wang 默认伙伴和登录徽标时，仅重新编译业务和烘焙一张图，复用 73 项资源，未重新压缩任何地图。

| 微信 local 测试 | 三轮中位数 | 实际变化 |
|---|---:|---|
| 无改动 | 1.25 秒 | 只输出 288 字节差异清单 |
| 只改一个压缩资源 | 1.34 秒 | 改动 NOTICE.txt，重新压缩 1 个 AB，复用 73 项 |
| 只改登录徽标 | 1.99 秒 | 只烘焙 crest.png，跳过业务编译 |
| 只改 Wang 业务 | 2.40 秒 | 更新业务包及索引，复用 74 项资源 |
| 同时改业务和徽标 | 2.36 秒 | 编译与烘焙并行，差异包共 1,201,167 字节 |

本次使用 Wang 1.0.7。三轮首包为 6.66–7.55 秒，默认热更为 2.35–2.44 秒。计时从启动 PowerShell 到命令退出。只计到完整工程组装结束，中位数分别为 5.05 秒和 1.74 秒。加上 `-Verify` 后热更仍复用未变内容，生成的工程及差异包与默认热更逐字节一致。旧流程的 8.63 秒含完整回归，比较相同验证范围应看 3.82 秒。

升级到 Wang 1.0.7 时，另一次包含首次编译 Wasm 运行时的构建耗时 62.24 秒。这次记录来自优化前的兼容性验证，未纳入三轮中位数。

在 FlyPet3D 项目根目录准备好原生工具后运行 `python3 tests/native-update.py macos`，目标也可选 `ios` 或 `android`。另运行 `pwsh -NoProfile -File tools/check-main.ps1 -Mac`、`python3 tests/streaming.py` 和 `python3 tests/wechat-update.py` 可复测。两个项目的内容规模、平台、缓存状态和验证流程不同。要定位团结的耗时，需对齐这些条件并对照导入、编译、压缩、签名等分段日志，不能用上表推算引擎性能倍数。

## 文档

- [项目与模板](docs/projects.md)
- [编辑器工作区](docs/unified-editor.md)
- [场景与组件](docs/components.md)
- [UI](docs/ui.md)
- [Player 构建](docs/players.md)
- [各平台图形后端](docs/graphics-backends.md)
- [Web 与小游戏](docs/mini-games.md)
- [业务模块边界](docs/business-modules.md)
