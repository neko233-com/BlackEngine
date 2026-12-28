# BlackEngine

BlackEngine 是以 Wang 编写的 2D/3D 游戏引擎、原生编辑器和工具链。引擎自有模块与库在本仓库中维护；GUI、通用 Wang 包和第三方依赖按各自锁文件解析。

## Release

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

桌面只发行 Full。Editor 内置 wang-gui 和一套字体。首次启动在后台准备 Wang。「文件 → 下载中心」可并行安装、重装或卸载 BE 管理的组件。项目维护、桌面、Web、Android、iOS 和特效导出直接使用原生 Wang，无需 PowerShell。参见[下载中心](docs/desktop-distribution.md#下载中心)及[离线镜像](docs/bootstrap.md)。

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

桌面安装包不附带游戏 Demo。首次启动创建本地空白场景。可用示例名、Git 仓库或 HTTPS ZIP 创建项目，详见[模板初始化](docs/projects.md)。

```sh
./be template list
./be template init demo3d ../MyGame
./be template init --http https://codeload.github.com/neko233-com/BlackEngine-demo-ios/zip/1de67a14a37d6ab5491b7a2fae68bc225e518ce0 ../MyIsland
```

## 开发

首次贡献请读 [PR 规范与验证指南](CONTRIBUTING.md)。在 BE 主窗口使用 [BuildConfig 构建流水线和 CDN 管理](editor/README.md#buildconfig-构建流水线)。

用 [PM 工作台](editor/README.md#pm-工作台与设计参考图)安排功能和美术交付。项目 `PM/` 与 `assets/` 同级，`assets/` 下以 `_` 开头的文件或目录可预览且不入包。

源码命令由 [Wang 入口](tools/be.wang) 执行。以下示例在仓库根目录运行。Windows 使用 `wang.exe`。

```sh
../wang/target/release/wang run tools/be.wang -- dev
../wang/target/release/wang run tools/be.wang -- impact src/tools/ModulePolicy.wang
../wang/target/release/wang run tools/be.wang -- test module_policy
../wang/target/release/wang run tools/be.wang -- build
```

编辑器和制包要求 [锁定发行版](editor/wang-release.json) 的编译器和宿主库。若同级仓的 Release 摘要不同，将 `WANG_EXE` 设为锁定编译器的绝对路径。也可将入口编译为独立工具。以下命令使用已配置的 `WANG_EXE`。

```sh
"$WANG_EXE" build-bin tools/be.wang --backend native --no-plugins -o build/cli
build/cli/blackengine prepare-gui
build/cli/blackengine editor check
build/cli/blackengine unit desktop_targets,installed_startup
build/cli/blackengine self-test
build/cli/blackengine pack --out dist/local-full
```

[增量开发](docs/fast-dev.md)和[桌面制包](docs/desktop-distribution.md)使用以上入口。Windows x64 生成 ZIP 和 MSI，Apple Silicon 生成 ZIP。旧版专用脚本尚在迁移，直接执行剩余的 `.ps1` 仍需要相应解释器。

## 引擎

[Logger 和 DebugConsole](docs/engine-log.md) 的开关保存在项目的 `logger.settings.json`。默认开启 info、warn、error，关闭 debug 和调试窗口。要在测试包中查看日志，启用 `DebugConsole` 后重新打包。四个日志级别可分别开关。

- Entity、Component、Scene、Prefab、Canvas、输入、渲染和物理都位于 BlackEngine 仓库的源码模块中。
- 物理使用确定性固定 tick；渲染与模拟解耦。
- 内置游戏库位于 `packages/`；业务产品和第三方模块按需作为外部依赖。
- [Wwise 音频接入](docs/sdk-macros.md#wwise) 使用独立兄弟仓库 `BlackEngine-Wwise`。通过 `be sdk list SDK_WWISE` 查询，默认关闭。引擎不附带 Wwise SDK 和音库。
- Editor 使用独立锁定的 `wang-gui`；不会将 GUI 源码复制进 BlackEngine。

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
