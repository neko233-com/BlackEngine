# Windows x64 工具发行

本页适用于 BlackEngine 引擎、编辑器和 PM。游戏导出仍走[玩家流程](windows-player.md)。

## 安全查看计划

在引擎仓库用 PowerShell 7.7+ 执行以下命令。前两条各打印一行 JSON，第三条在内存中核对两个计划及安装目录结构。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 pack plan
pwsh -NoProfile -File ./tools/be.ps1 pack plan msi
pwsh -NoProfile -File ./tools/test-windows-release.ps1
pwsh -NoProfile -File ./tools/test-windows-release.ps1 -Source
```

计划的 `format`、`artifact`、`launcher` 和 `installer` 分别表示格式、预期输出、原生编辑器及安装配置。两种计划均为 `install=false`。查看计划不会检查本地工具链、访问 Git、创建暂存目录、构建、打包或安装。第三条命令使用精确文件清单和内存 XML。加 `-Source` 后还会用本地文件白名单检查实际源码、预期产物路径和示例资产摘要，不生成发行物。以上检查无法验证安装成功。

Windows ZIP 和 MSI 都按 Full 选择组件，默认带 `Model.exe`、`MmdInspect.exe` 和 `WangFetch.exe`。在计划中查 `withModel` 和 `withDownloader`。使用打包脚本可分别排除模型预览工具或下载器。关闭两项时仍保留 Reef、Dungeon、Pet 及公共的资源 GUID 工具。Core 是[单独的桌面配置](desktop-distribution.md)，不受 Windows 打包参数影响。

```powershell
& ./scripts/pack.ps1 -Plan -WithModel:$false
& ./scripts/pack.ps1 -Plan -Msi -WithDownloader:$false
& ./scripts/pack.ps1 -Plan -WithModel:$false -WithDownloader:$false
```

两项均关闭时，计划同时排除三个可执行文件和对应的 `tools/model-preview.ps1`、`tools/plugin.ps1`。发行时沿用核对过的开关。选择下载器时，构建机还要有同级 Wang 仓库的 `scripts/wang-fetch.ps1` 及其构建输入。安装后直接使用随包客户端。

## 生成发行物

仅在明确需要发行时运行下列命令之一。开发流程见[工作区指南](unified-editor.md)。

| 需求 | 命令 | 输出 |
| --- | --- | --- |
| 默认免安装 | `pwsh -NoProfile -File ./scripts/pack.ps1` | `dist/blackengine-<版本>-windows-x64.zip` |
| 按用户安装 | `pwsh -NoProfile -File ./scripts/pack.ps1 -Msi` | `dist/blackengine-<版本>-windows-x64.msi` |
| Windows 公开 release | `pwsh -NoProfile -File ./scripts/pack-release.ps1` | ZIP、MSI 和包含两项的 `SHA256SUMS.txt` |

`pack.ps1 -Msi` 是默认关闭的开发打包开关。公开 Windows release 用 `pack-release.ps1` 只构建一次 Full 目录，分别生成并校验 ZIP 与 MSI，再写一份包含两项的摘要；它不会执行安装。`pack-release.ps1 -Plan` 可在任意宿主查看组合计划。实际构建依赖 Windows x64、WiX 5/7、Git、匹配的 Wang 编译器以及编辑器锁定的 GUI 缓存。

GitHub 正式版在上传前合并两个宿主的产物。Windows 目录来自 `scripts/pack-release.ps1`，Mac 目录来自 Apple Silicon 上的 `scripts/pack-universal.ps1 -Target macos-arm64`。以下命令核对同版本的 Windows ZIP、MSI、macOS ZIP 与两份原始校验清单，再生成供更新器使用的合并清单。此步骤不需要窗口或 GPU。

```powershell
pwsh -NoProfile -File ./scripts/verify-desktop-release.ps1 -Version $version -Windows $windowsArtifacts -Mac $macArtifacts -Out ./build/SHA256SUMS.txt
```

也可用 `scripts/publish-desktop-release.ps1 -Version $version -Windows $windowsArtifacts -Mac $macArtifacts` 检查完整的上传清单。等各平台验收通过、版本和 CHANGELOG 已提交到公开 `main` 后，加 `-Publish`。它先上传到 GitHub 草稿，逐项核对服务器返回的大小和 SHA-256，再公开发布。上传中断可用同一命令继续；若草稿中有内容不匹配的附件，先检查草稿。

两台机器应从同一已审查的提交打包。制包期间若主线继续前进，可给发布脚本同时传 `-BuildCommit` 和 `-WindowsRun`。脚本仍要求本地 main 与公开远端完全一致，还会检查指定提交属于主线，核对 Windows 构建来源仓库、分支、工作流、成功状态及完整提交号，再读取该提交的版本和变更记录。标签必须指向制包时的提交。

两种格式共用[桌面 Full 暂存](desktop-distribution.md)。核心工具和模板逐项选取，额外的 Windows 创作依赖按 `scripts/windows-authoring.txt` 加入，包括预览、玩家导出和编译输入。保留旧版命令入口、两套私有字体和许可证、PM 与离线页面、UI 预设、2D 着色器和资产库。源目录中的测试、工作区和未列出的模型不随包分发。桌面工具链只供创作端使用。ZIP 逐条回读，MSI 用 WiX 反编译并核对文件摘要、身份和快捷方式。

### Windows x64 创作工具

Full 包包含 Windows 平台声明和 `sdk/windows-x64/wang_embed.lib`。内置 SDK 的回执校验 Wang 编译器、ABI 2 头文件、库和系统依赖。发行工具从指定的 Wang 提交归档构建，用临时 C++ 程序进行链接和 ABI 校验。安装后构建 Windows 玩家不再需要相邻的 Wang 源码或 Rust 工具链，仍需要 Windows SDK、MSVC 和项目选用的图形工具。

手动触发 Windows desktop artifacts 时，`sdk` 输入使用 [统一 Wang 发布记录](../editor/wang-release.json) 中的完整提交。Windows 任务核验同版本的 Editor MSI、编译器、Web SDK ZIP 和 Embed 源码，再从同一份 Full 目录生成 ZIP、MSI。发布前运行 `pwsh -NoProfile -File ./tools/test-kiri-updates.ps1`。

## 使用与复验

- 解压后保留完整目录。入口为 `bootstrap/windows-x64/bin/Editor.exe`，MSI 的 **BlackEngine Studio** 快捷方式无参数直接指向该文件。启动该原生程序无需安装 PowerShell、Git、Wang 或 C 编译器。旧 `studio.ps1` 仍供 PowerShell 7.7+ 用户使用。
- WiX 5 或 7 只用于构建 MSI，按 `WIX_EXE`、`build/wix5/wix.exe`、PATH、Program Files 顺序解析。安装目标仍为 `%LOCALAPPDATA%\Programs\BlackEngine`，沿用独立的 BlackEngine Tools 升级标识。
- 作者脚本和玩家导出仍有单独的 PowerShell、平台 SDK、链接器和运行时要求。工程保存在发行目录外。
- 本轮 `tools/test-windows-release.ps1 -Source` 在 macOS arm64 上核对 1,029 个源码输入。ZIP、MSI 和 WiX 文件表均规划 1,088 个文件。原生 Windows 制包、安装、升级及卸载需在 Windows x64 上验收。

- Windows Installer [按前三段比较版本](https://learn.microsoft.com/en-us/windows/win32/msi/productversion)。本工具的 `X.Y.Z-preview.N` 映射为 `X.Y.(Z×256+N)`，正式版取 N 为 255。X、Y、Z 限 0 到 255，预览号限 0 到 254。发行文件名保留原始版本。
- 另行验收时，分别从解压目录和安装快捷方式打开可信的临时 2D、3D 项目，检查窗口、字体、模板、素材目录和 PM。安装版另验升级、卸载、旧产品和用户项目保留。记录实测范围，勿将计划和 XML 校验计为安装验收。
