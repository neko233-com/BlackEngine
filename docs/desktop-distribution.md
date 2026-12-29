# 桌面编辑器的本机发行目录

## 拿到安装目录后

保持整个目录结构，直接打开 `bootstrap/<target>/bin/Editor`，Windows 使用 `Editor.exe`。目标目录名例如 `macos-arm64`、`windows-x64`、`linux-x64`。直接启动预编译程序无需 PowerShell、Git、Wang 或本机编译器，图形窗口仍依赖[系统图形环境](desktop-runtime.md)。

无参数启动先进入项目中心。可以选择最近的工程，打开工程目录、`project.toml` 或 `blackengine.project.json`，也可以新建 2D 或 3D 工程。打开项目不执行项目代码。使用 `BLACKENGINE_OFFLINE=1` 禁止联网。启动检查和截图模式不触发自动下载。

## macOS Apple Silicon 安装

打开 DMG，把 BlackEngine 拖到 Applications。也可以使用 [install.sh](../install.sh) 安装到当前用户的 Applications 目录，见[离线安装和校验](install.md)。预览版使用本地 ad hoc 签名，未做 Apple 公证。保留应用包中文件的相对位置，打开工程不会更改应用内容。

## Windows x64 安装与打开工程

MSI 为当前账户安装到 `%LOCALAPPDATA%\Programs\BlackEngine`。从开始菜单选择 **BlackEngine Studio** 打开项目中心。右键单个 `project.toml` 或 `blackengine.project.json`，选择 **Open project in BlackEngine** 直接进入对应工程。Windows 11 上该入口可能位于“显示更多选项”中。普通 TOML 和 JSON 文档的默认应用保持不变。便携 ZIP 可直接运行 `bootstrap\windows-x64\bin\Editor.exe`，不会注册右键菜单。

从可信发布渠道取得 [install.ps1](../install.ps1)、MSI 和匹配的 `SHA256SUMS.txt` 后，把三者放在同一目录。以下命令中的文件名为预览版示例，请替换为实际下载的版本。

```powershell
$msi = '.\blackengine-0.4.14-preview.1-windows-x64-Full.msi'
.\install.ps1 -Package $msi -VerifyOnly
.\install.ps1 -Package $msi
```

不传 `-Package` 时，脚本从 GitHub 获取最新稳定版，预览版需显式提供本地安装包。关闭运行中的编辑器后再升级。安装器沿用原有升级标识，拒绝降级。卸载可在 Windows 的“已安装的应用”中完成。

## 下载中心

使用 `--bundled-wang` 的安装包内置经校验的编译器和宿主库，下载中心只读显示这两个文件的状态。以下安装、卸载和自动准备编译器的说明适用于独立下载工具链的发行版。

在「文件 → 下载中心」或「窗口 → 下载中心」查看组件状态。可以在一个下载运行期间继续安装其他组件，关闭面板后任务仍在后台执行。重装和卸载需再次点击确认。只处理 BE 私有目录中带对应管理回执的组件，保留系统软件、外部安装、工程和签名密钥。手动卸载 Wang 后不会在下次启动自动安装，显式编译时会重新准备。

安装目录中的 `be` 是原生 Wang 程序。Windows 使用 `be.exe`。用户和 Agent 可在没有 PowerShell 的机器上直接调用以下命令。

```sh
./be download list
./be download status wang android
./be download install wang node
./be download reinstall wang
./be download uninstall node
./be new ../Empty
./be template init demo2d ../MyGame
./be check ../MyGame
./be build ../MyGame
```

下载命令返回 `be.downloads/1` JSON，包含每个组件的 `id`、`version`、`supported`、`ready`、`managed`、`systemVersion` 和 `error`。一项失败时退出码非零，其他组件仍可完成。重装首先在临时目录下载、校验、解压，校验失败保留原版本。可选 `--mirror` 接受绝对目录或 HTTPS 地址。默认安装目录为用户 LocalApplicationData 下的 `BlackEngine/toolchains`。可通过 `BLACKENGINE_RUNTIME_ROOT` 选择独立绝对路径。

桌面直编支持空白场景和 Frame API 2 的标准 2D、3D 工程。macOS 输出本地签名的应用和 ZIP。命令行和「平台构建设置 → 构建环境」共用 Wang 原生导出器。以下导出均无需 PowerShell 或 Node.js。

| 目标 | 下载中心组件 | 原生命令 |
| --- | --- | --- |
| 桌面 | Wang | `./be build ../MyGame` |
| Web | web | `./be player web ../MyGame` |
| Android | android、android-sdk | `./be player apk ../MyGame` 或 `./be player aab ../MyGame` |
| iOS | ios、xcodegen、xcode | `./be player ios ../MyGame` |

`./be download install web` 直接使用 Wang 发布的 Web SDK，缺少的玩法运行库由锁定编译器从空入口生成，并核对摘要。Windows 上可单独运行 `be.exe download install windows-embed` 获取动态库和头文件。常规桌面游戏无需手动安装 Embed。SDK 与工程分开保存。签名 APK 和 AAB 供开发测试，上架前请用自己的发行密钥签名。iOS 产物为可直接打开的 Xcode 工程 ZIP。

原生导出读取 `assets/particles.json`、`assets/post.json` 和 `logger.settings.json`，按启用项加入粒子、调色、泛光、暗角和 DebugConsole。已启用 Live2D 的工程可通过 `./be download install live2d` 准备模型烘焙工具，浏览器还需 `live2d-web`。默认不附带模型或评估器。原生导出使用本地资源，不自动配置热更新服务。

Android 运行库为 `android`，SDK 工具链为 `android-sdk`。先阅读许可，确认同意后再执行 `./be download install android android-sdk --accept-licenses`。iOS 运行库为 `ios`，其余工具分别为 `xcodegen`、`xcode` 和 `simulator`。首次安装 Xcode、账户登录、Apple 许可及真机签名仍需本人操作。系统组件由 Xcode 管理卸载。

## 构建环境

桌面只发行 Full。Editor 内置 wang-gui 和一套字体。打开「文件 → 平台构建设置 → 构建环境」，选择桌面与网页、Android 或 iOS，点击「检测环境」。再次点击安装按钮才会下载依赖。请先阅读并接受相应许可。安装完成后可以在同一窗口构建可信项目并复制输出路径。未指定目录时，每次构建在项目的 `build/` 下创建新目录。

安装版没有 PowerShell 组件、脚本或回退入口。下载中心和命令行共用同一套 Wang 代码。旧命令前缀已移除。用 `be help` 查看支持的操作。

```sh
./be platform list
./be platform install desktop
./be platform install android --accept-licenses
./be platform install ios
./be platform install ios --simulator
./be player macos ../MyGame
./be player web ../MyGame
./be player apk ../MyGame
./be player aab ../MyGame
./be player ios ../MyGame
```

- 桌面使用 Wang。Web 还需 `./be download install web`。macOS 和 Windows 各自在本机构建。
- Android 需要数 GB 空间。确认[Android SDK 许可](https://developer.android.com/studio/terms)后，安装 Temurin 17、SDK 35、Build Tools 35.0.0、NDK 27.2、CMake、平台工具和 bundletool。可用 `platform status android` 查看进度。不安装模拟器。正式签名仍需自己的密钥。
- iOS 在 Apple 芯片 Mac 上使用。缺少 Xcode 时打开 App Store。自行完成首次启动与许可后重新点击安装，Full 会下载并校验 [XcodeGen 2.49.1](https://github.com/yonaskolb/XcodeGen/releases/tag/2.49.1)，也可补齐 Metal 工具链及可选的模拟器。解压导出的 ZIP 后直接打开 `BlackEngine.xcodeproj`，真机签名由开发者完成。

编译器、Web SDK 和 Windows Embed 直接从 [Wang 发布镜像](https://github.com/neko233-com/wang-mig/releases) 按锁定的版本与架构下载。可用 `BLACKENGINE_WANG_MIRROR` 指定保存同名官方归档的绝对目录或 HTTPS 基址。Android 和 iOS Embed 使用同版 BE 发布页的独立组件，支持 `BLACKENGINE_PLATFORM_MIRROR`。单次调用可用 `--mirror` 覆盖。同名归档也可放在安装目录旁。所有组件均校验 SHA-256。设置 `BLACKENGINE_OFFLINE=1` 后只读取本机文件。查看每项的文件名和摘要可运行 `./be download list`。

## 工程维护

```sh
./be status
./be doctor --context
./be agent tools
./be editor inspect ../MyGame scene
./be asset verify ../MyGame
./be modules plan ../MyGame
./be maintain --dry-run
./be update check
```

`maintain` 仅清理已过期、未加锁且有 BE 所有权标记的运行缓存。安装版只包含面向项目的原生工具。下方制包与仓库验收命令供引擎维护者在源码仓库使用。

## 按需获取示例

Full 只附带示例索引和校验清单。可运行 `./be template init demo3d ../MyGame` 通过 HTTPS 下载并新建。原生入口也可复用已校验的本地示例缓存。自定义 [Git 仓库或 HTTP ZIP](projects.md) 同样通过 `be template init` 初始化。

需要预取时，以下命令分别展示 HTTPS 和 Git 两种下载方式。

```sh
./be demo list
./be demo fetch demo2d http
./be init template 2d ../MyGame
./be demo fetch demo3d git
./be init template 3d ../MyWorld
```

2D 使用 `demo2d`，3D 和 HD2D 使用 `demo3d`。命令只下载所选示例，读取 [版本清单](../templates/demos.lock.json) 固定的 BlackEngine 提交并逐文件校验 SHA-256。缓存位于用户工具链目录下的 `demos/<提交>/<名称>`，不会写入安装目录。下载完成后可设置 `BLACKENGINE_OFFLINE=1` 离线使用。源码仓库中的本地模板仍可直接使用。

默认 `http` 走 GitHub HTTPS，无需 Git。可在传输方式后指定 HTTPS 镜像。HTTP 镜像按 `<地址>/<提交>/<文件路径>` 提供原始文件，Git 镜像需包含同一提交。可用本机回环 HTTP 测试镜像。缓存校验失败时，请保留自己的修改，将损坏的缓存目录移开后重新获取。

```sh
./be demo fetch pet
./be demo pet check
./be demo fetch lessons
./be demo clone https://github.com/neko233-com/BlackEngine-Demo2D.git ../Demo2D
```

独立项目可用 `demo clone` 将 HTTPS Git 仓库克隆到新目录，保留 Git 元数据。克隆后先检查来源，再决定是否运行。

## 制包方选择组件

只生成 Full。源码仓库通过 [tools/be.wang](../tools/be.wang) 编译原生应用，并在新目录内按[文件清单](../tools/source/full.txt)组装。用户工程、游戏示例和移动 SDK 不进入发行包。正式打包默认单独下载已发布 Wang。选择 `--bundled-wang` 时，打包器核对发行锁中的编译器与宿主库摘要，将两者一起内置。仅预览版可使用独立锁定的源码快照，包内清单会标明来源。原生播放器从固定的 Wang 入口解析相对导入。字体在 `bootstrap/<目标>/bin/fonts` 各保存一份，GUI 源包只包含源码和清单。

在仓库根目录将 `WANG_EXE` 设置为与 [发行锁](../editor/wang-release.json) 匹配的编译器，准备同级 Wang 仓库的许可和 WangFetch 源码。制包不编译或复制桌面 Embed SDK。Windows 的 MSI 发布机还需要 WiX 5。

```sh
"$WANG_EXE" run tools/be.wang -- prepare-gui
"$WANG_EXE" run tools/be.wang -- plan --target macos-arm64
"$WANG_EXE" run tools/be.wang -- stage --out build/source-full
"$WANG_EXE" run tools/be.wang -- verify --out build/source-full
"$WANG_EXE" run tools/be.wang -- pack --out dist/local-full
```

`plan` 可跨平台查看。制包和验收使用对应原生宿主。输出目录应在仓库内且尚不存在。打包后重新解压核对每个文件，再生成 SHA256SUMS.txt。Windows 同时生成 MSI 并解包核对。

### Windows 制包和验收

[Windows desktop artifacts](../.github/workflows/windows-desktop.yml) 仅在原生 Windows x64 运行。默认从[发行锁](../editor/wang-release.json)获取 Wang 稳定版，并核验发布标签、MSI、编译器和宿主库。选择 `bundled_wang=true` 会把这套官方工具链装入 `bootstrap/windows-x64/toolchain/`。

引擎预览版需要尚未发布的语言功能时，可选择 `snapshot_preview=true`。该模式按 [wang-main.lock](../tools/source/wang-main.lock) 的完整提交构建编译器与宿主库，记录 SHA-256 和实际体积，并强制内置。两种模式均可省略 `sdk`。若提供，必须与所选模式锁定的完整提交一致。

两条流程均生成 ZIP、MSI、安装脚本和摘要清单。工作流只上传构建产物，不创建公开 Release。选择 `verify_install=true` 会在一次性运行器上执行安装、文件摘要、项目中心、快捷方式、右键菜单、修复与卸载检查。跨平台的 `be msi-plan --target windows-x64` 仅生成 WiX 配置，不能作为 Windows 安装成功的证据。

## 在临时安装目录验收 Full

```sh
"$WANG_EXE" run tools/be.wang -- accept build/source-full --demos
"$WANG_EXE" run tools/be.wang -- test-exports build/source-full build/MyGame build/export-test desktop,web,apk,aab,ios
```

`accept` 在独立用户目录运行，覆盖重复启动、下载中心、损坏重装、GUID、Agent、桌面构建和卸载。选用 `--demos` 时，本地 Git 需要包含锁定的示例提交。导出验证使用已准备的 SDK 和指定的可信项目。微信、抖音使用 `wechat,douyin`，需要 2D 项目、Web 组件和 Node，模拟测试需设置 `BE_TEST_NODE`。不自动安装系统 SDK、操作设备或发布。

以下保留旧版本的验收记录。

### 0.4.2 离线安装包复验

Apple M4、macOS arm64，使用随包 Wang 和 v0.4.0 GUI。解压路径和工程路径均含中文、空格。消费者的工具 PATH 为空。下载器单独用回环 HTTP 测试仓库，无需访问外部代码托管服务。

| 范围 | 实际结果 |
|---|---|
| 解压与启动 | 134 个文件，12 个应用及 Wang 的执行位与本地签名有效。首次启动复制的 `AGENTS.md` 与安装版指引字节相同。两次启动检查合计 1,356 ms |
| 旧工程 | 从 0.4.1 升级后，应用身份、带自定义标题的设置、场景、玩法源码和自定义 `AGENTS.md` 五个文件摘要保持不变。升级后可继续预览并提交标题。旧工程的帧接口[需单独迁移](frame-api.md#升级旧工程) |
| 编辑与冲突 | 18 个工具，两个物体组成的 Prefab 可撤销、重做。设备定义变化时拒绝旧候选，重新预览后保存 1080×1920。另验单节点、批次、无变化和读取场景，合计拒绝 5 组不匹配请求 |
| 模板与模型 | 两个 gameplay 工程的主入口和玩法共 4 项检查通过。10 次缺少工具或测试夹具的调用在构建前拒绝。GLB 读取 8 个网格、13,584 个三角形，改到中文路径后直读和 GUID 均通过 |
| 模块与包 | 离线预览 `tween`、`wjson`。3D 工程按 Web 目标高档裁切，WBC 83,196 字节、7 个模块、84 个方法、未解析 0。第二次构建命中缓存，拒绝损坏的候选清单，未安装热更 |
| 工具与下载器 | 暂存 7,066 ms，离线准备与复核 309 ms。3 个引用归并成 2 个本地库，并发峰值 2，首次 1,137 ms、复用 435 ms、复用新增请求 0 |
| 源码一致性 | 独立源树构建的 Editor、AgentCli、GltfInspect、PackageInspect、ModulePack 与发布包逐字节相同。运行后复核 134 个文件，安装树未改变 |

本次针对本机离线项目、模块和编辑命令。沿用既有 HD 模型读回数据，没有重跑显示帧率矩阵。MMD 安装入口另用用户授权的本地 PMX 验证，10 张贴图的 GUID 和摘要均匹配。用户素材、截图和工具测试夹具均未随包分发。开发者签名和公证、Windows/Linux 原生分发、正式游戏导出和实体设备未验。

当前安装包请按[原生验收步骤](#在临时安装目录验收-full)复验。

### 0.4.1 升级复验

2026-12-22 在 Apple M4 的两个独立解压目录之间升级。先让 0.4.0 在空的受管用户目录创建 Demo3D，修改标题，再让 0.4.1 首次运行。同一工程得到复用。虽然打包时生成的两个新建模板有不同的 `applicationId`，原工程的 `player.settings.json`、场景文件及修改后的标题都被保留。随后按[多节点示例](agent-cli.md#一次修改多个场景节点)修改两处，预览的 `nextRevision`、保存结果与磁盘 SHA-256 一致。

本次 Full 暂存耗时 17,464 ms。空搜索路径下的两次启动检查共 1,109 ms，离线准备与校验共 294 ms。批量变更在准备工具链前通过。两个回环库首次获取耗时 1,142 ms，并发峰值 2。复用耗时 451 ms，新增请求 0 个。解压后验证 124 项。九个预编译应用中只有 Editor 的内容发生变化，模型程序沿用上一版的 HD 验收。版本和缓存状态不同，这些单次记录只说明相应操作已经完成。

### M4 桌面验收

2026-12-22 在 Apple M4 上构建 `v0.4.0`，目标为 `macos-arm64`。使用[验收脚本](../tools/test-desktop-ready.ps1)和本地 PMX 进行无窗口验收。消费端的 `PATH` 为空，`HOME`、`USERPROFILE` 和私有运行目录均隔离。Release 编译器来自 [Wang 7d7f4a0](https://github.com/neko233-com/wang-mig/commit/7d7f4a07fc5cff40afc58028ca2d2ea3947282f3)，SHA-256 为 `889B115949EF5A4DE608BC3AD17C4F1A638FDF79FE5CF24C976093BC6E6C16BA`。

| 检查 | 实测结果 |
|---|---|
| Full 暂存 | 9,612 ms，124 个文件，9 个应用，分别为 `editor`、`probe`、`pet`、`agent`、`reef`、`dungeon`、`model`、`mmd-inspect`、`fetch` |
| 两次 `editor startup-check` | 共 1,381 ms，首次创建 Demo3D，第二次复用。未计交互窗口首帧 |
| 编辑已有工程 | `be.agent/1` 返回可编辑字段，受版本保护的预览与提交一致，两次非法操作均拒绝 |
| 原生 Agent CLI | 18 个工具，两个物体组成的 Prefab 可撤销和重做，下一进程恢复初始状态。分别拒绝缺文件和缺应用记录 |
| `setup --offline --jobs 2` 加 `setup --offline --verify` | 共 299 ms，私有编译器摘要与暂存输入一致，两个无效的外部编译器路径不影响选用随包工具 |
| [WangFetch](plugin-downloader.md#如何复验) | 三条引用合并为两个库。回环 HTTP 并发峰值 2，首次 1,091 ms，复用 495 ms，新增请求 0 个 |
| `model check` | 5,907 ms，116,537 个顶点、167,896 个三角形、219 根骨骼、10 张贴图。漫反射缺失 0。动作为程序待机 |
| ZIP 复验 | 解压后校验全部 124 项，9 个程序及 Wang 的执行位和本地签名均有效。清洁源码归档构建的 Editor 和 AgentCli 分别与包内二进制 SHA-256 一致 |

独立的 HD 验收通过同一模型程序读取 1920×1080 离屏图。静止、待机、特写三张 PNG 与本地基准逐字节一致。角色、导入数据与图像均未进入发行包。`doctor --context` 检查过系统图形上下文和 RGBA8 读回。离屏验证不覆盖实体刷新率、手柄或交互编辑器试用。ZIP 采用本地临时签名，缺少 Developer ID 签名及 Apple 公证。

### 上一版 M4 基线

此前版本单次记录为暂存 5,294 ms、两次启动检查 1,556 ms、离线准备与复核 403 ms、插件首次获取 1,335 ms 和复用 615 ms。编译器和构建缓存条件未固定为同一组，不能据两次计时推断提速或回退。

## 分项复验

从源码仓库运行 `be self-test` 检查平台计划、路径限制和 MSI 安装程序配置。对本机 Full 执行 `be verify --out build/source-full`、`be accept build/source-full --demos`。完整导出验收参见上面的 `test-exports` 示例。保留每个平台的 JSON 回执，分别说明模拟器、GPU 和真机覆盖。
