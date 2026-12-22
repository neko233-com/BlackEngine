# 桌面编辑器的本机发行目录

## 拿到安装目录后

保持整个目录结构，直接打开 `bootstrap/<target>/bin/Editor`，Windows 使用 `Editor.exe`。目标目录名例如 `macos-arm64`、`windows-x64`、`linux-x64`。直接启动预编译程序无需 PowerShell、Git、Wang 或本机编译器，图形窗口仍依赖[系统图形环境](desktop-runtime.md)。

零参数启动从可执行文件位置定位引擎。首次启动将 `Projects/Demo3D` 的指定文件复制到用户主目录下的 `BlackEngine/Projects/Demo3D`，Windows 使用 `USERPROFILE`，macOS 和 Linux 使用 `HOME`。编辑发生在用户副本。下次启动会复用带 `.blackengine-starter` 标记的有效工程。遇到同名未标记目录、损坏工程或受限沙箱会停止并保留现有内容。可显式选择有权限的工程，不要覆盖用户目录。

创作脚本使用 PowerShell 7.7+。在安装根目录检查运行环境及随附演示，准备私有 Wang 和 GUI 时参见[工具链首启](bootstrap.md)。编译和平台导出仍可能需要链接器与目标 SDK。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 doctor
pwsh -NoProfile -File ./tools/be.ps1 demo pet check
```

## 制包方选择组件

| 选择 | 预编译入口和随附文件 |
| --- | --- |
| Core | Editor、DesktopRuntimeProbe、Pet、GltfInspect，私有字体及许可、Demo3D 种子、安装模板、脚本、私有 Wang 与锁定 GUI 压缩包。默认不带 MMD 查看器和下载器 |
| Full | 在 Core 基础上增加原生 [Agent CLI](agent-cli.md)、PackageInspect、ModulePack、Reef 和 Dungeon，默认带模型工具和下载器。Windows x64 另有[创作工具与兼容入口](windows-release.md) |
| `-WithModel` | Model、MmdInspect 和模型预览入口。模型与动作由用户在运行时选择 |
| `-WithDownloader` | WangFetch 和插件命令入口。构建时使用同级 Wang 源码树的 `scripts/wang-fetch.ps1`，安装后只启动已校验的原生客户端 |

所有配置都附 `licenses/Wang-MIT.txt`，对应随包的 Wang 编译器和可选 WangFetch。制包时从同级 Wang 仓库的 `LICENSE` 原样复制。当前审核的 Git blob 为 `c48c8fd54fdf20d1a7fc203ea587300e6e0301f1`，版权行为 `Copyright (c) 2026 neko233-com`。只接受该原文的 LF 或 CRLF 文件。若上游许可变化，先复核出处和新文本，再更新[制包脚本](../scripts/desktop-distribution.ps1)中的摘要。字体许可另见 `bootstrap/<target>/bin/fonts/OFL-*.txt`。

两种配置都带 `tools/asset-guid.ps1` 和 `tools/asset-guid-map.ps1`。Core 可显式开启模型或下载器，Full 可分别关闭。先用 Plan 查看 `apps`、`files`、`withModel` 和 `withDownloader`。Stage 和 Verify 使用相同的配置与目标。Plan 可跨目标查看，Stage 和 Verify 只接受当前宿主。

```powershell
& ./tools/desktop-distribution.ps1 -Action Plan -Profile Core -WithModel -WithDownloader
& ./tools/desktop-distribution.ps1 -Action Plan -Profile Full -WithModel:$false -WithDownloader:$false
pwsh -NoProfile -File ./tools/desktop-distribution.ps1 -Action Plan -Target linux-x64 -Profile Full -WithModel -WithDownloader
pwsh -NoProfile -File ./tools/desktop-distribution.ps1 -Action Stage -Profile Full -WithModel -WithDownloader -Out ../BlackEngine-stage
pwsh -NoProfile -File ./tools/desktop-distribution.ps1 -Action Verify -Profile Full -WithModel -WithDownloader -Out ../BlackEngine-stage
```

Stage 需要已验证的 GUI Git 缓存和匹配的 Wang 原生编译器。源码树优先采用显式 `-WangExe`，其次为 `WANG_EXE`，最后只查同级 `../wang/target/release/wang`，Windows 使用 `wang.exe`。指定文件失效或默认 Release 缺失时停止，不自动换用其他编译器。下层 `bootstrap.ps1 -Action Stage` 要求显式 `-Wang`。安装版按[随包清单](bootstrap.md)校验和选择工具链。

在与仓库同卷的现有父目录下选择全新目标目录。先在私有临时目录生成文件，再核对暂存前后的编译器和随包副本。三者的 SHA-256 必须一致才会整体移动到目标目录。如果构建期间编译器变化，待编译器稳定后重试。生成目录不会执行系统安装或创建玩家发行包。

安装模板按源清单核对生产文件，排除测试目录和玩法测试。源码工程的模板保留原有测试校验和复制。安装目录不附下载缓存、用户工程、第三方角色模型或 Git 元数据。桌面私有工具链仅供创作端使用。

`distribution.json` 记录成员摘要和布局。发行方在首次使用前执行 Verify，检查增删文件、改写、链接、主机类型和应用摘要。Verify 只从待验目录读取 Wang 许可并独立核对受审摘要，无需访问同级 Wang 仓库。即使有人一起改写清单和许可，也会拒绝。安装包及其清单仍需通过独立可信渠道认证。缺少或损坏预编译组件时，从可信安装介质修复。普通资源镜像不提供这些程序。

## 在临时安装目录验收 Full

在源码仓根目录运行。制包端需要本机编译环境和锁定 GUI，回环测试服务需要 Git。脚本创建受管的临时 Full 目录、用户目录和两个本地测试仓库。消费端隔离 `PATH`，不可找到 Wang、Git、cc、Node 或 curl。结束后复核发行目录摘要，恢复环境并清理本轮目录。不安装、不打开交互编辑器，也不连接公网。

```powershell
pwsh -NoProfile -File ./tools/test-desktop-ready.ps1
pwsh -NoProfile -File ./tools/test-desktop-ready.ps1 -Context -Model './Characters/Actor.pmx'
```

两条命令任选一条，可加 `-WangExe` 指定构建输入。默认验证首次创建和复用 Demo3D、离线准备与校验、运行环境状态、并行拉取和离线复用。加 `-Context` 才创建图形上下文并检查 RGBA8 读回。加 `-Model` 只用预编译 [Model Studio](../examples/ModelStudio/README.md) 检查用户选择的本地模型和贴图，不保存图像。第三方模型不进入发行目录。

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

开发者在源码仓库中把 `$full` 设为解压后的受信根目录，按改动范围选择单项执行。

```powershell
pwsh -NoProfile -File ./editor/tests/preview_guard.ps1 -Engine $full
pwsh -NoProfile -File ./tools/test-installed-project.ps1 -Engine $full
pwsh -NoProfile -File ./tools/test-installed-modules.ps1 -Engine $full
pwsh -NoProfile -File ./tools/test-templates.ps1 -Installed -Gameplay -Engine $full
```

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

```powershell
pwsh -NoProfile -File ./tools/test-desktop-distribution.ps1
pwsh -NoProfile -File ./tools/test-desktop-distribution.ps1 -Stage
pwsh -NoProfile -File ./tools/test-windows-release.ps1 -Source
```

不带 `-Stage` 只检查十种桌面计划，包含默认 Core、Full、关闭可选项的 Full 和启用模型及下载器的 Windows Core。附加 `-Stage` 后会在临时 Core 目录校验许可和原文件的字节一致性，再改动许可和清单，确认 Verify 拒绝。

macOS arm64 的分项验收覆盖 Core、旧版关闭模型与下载器后的五应用 Full、2D/3D 模板 Create 和 Info、文件篡改、额外测试文件和重复目标拒绝。下载器从源码构建后在桌面暂存复用同一摘要。

macOS 上另选 `linux-x64` 核对 Core 和 Full 各自的默认值、Core 两项开启和 Full 两项关闭，四份计划均包含上述 GUID 工具。当前 `windows-x64` Full 的计划含 12 个原生入口。Windows 与 Linux 只核对计划。真实系统安装、签名、升级、全套桌面应用逐平台启动及玩家导出仍待独立验收。
