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

计划的 `format`、`artifact`、`launcher` 和 `installer` 分别表示格式、预期输出、启动脚本及安装配置。两种计划均为 `install=false`。查看计划不会检查本地工具链、访问 Git、创建暂存目录、构建、打包或安装。第三条命令使用合成文件清单和内存 XML。加 `-Source` 后还会用本地 Git 清单检查实际源码、预期产物路径和示例资产摘要，不生成发行物。以上检查无法验证安装成功。

## 生成发行物

仅在明确需要发行时运行下列命令之一。开发流程见[工作区指南](unified-editor.md)。

| 需求 | 命令 | 输出 |
| --- | --- | --- |
| 默认免安装 | `pwsh -NoProfile -File ./scripts/pack.ps1` | `dist/blackengine-<版本>-windows-x64.zip` |
| 按用户安装 | `pwsh -NoProfile -File ./scripts/pack.ps1 -Msi` | `dist/blackengine-<版本>-windows-x64.msi` |

`-Msi` 是默认关闭的开关。每次只生成选定格式，校验后更新本次产物和 `dist/SHA256SUMS.txt`，不会执行安装。脚本支持 `-Plan` 和显式 `-Version`，实际构建会通过 `blackengine.exe --mode version` 检查引擎版本。发行依赖 Windows x64、Git、匹配的 Wang 编译器以及编辑器锁定的 GUI 缓存。

两种格式共用同一个新建暂存目录。内容包括原生编辑器、两套私有字体和许可证、PM 与离线页面、引擎工具、模板、UI 预设、2D 着色器、资产库和 `tools/asset-library.ps1`。源码和素材由 Git 在计划的 `inputs` 中列举，读取当前工作区内容。未受版本管理的文件不会自动纳入，缺少必需项会终止。不要把项目和用户凭据加入这些目录。ZIP 逐条回读，MSI 用 WiX 反编译并核对文件摘要、身份和快捷方式。

## 使用与复验

- ZIP 解压后保留完整目录，在包含 `studio.ps1` 的一级目录运行 `pwsh -NoProfile -File ./studio.ps1` 选择工程。也可从任意目录用绝对路径调用启动脚本并传入工程目录。移动时保留同级的 `fonts`、`scripts`、`tools` 和 `templates`。
- MSI 生成支持 WiX 5 或 WiX 7，按 `WIX_EXE`、`build/wix5/wix.exe`、PATH、`Program Files\WiX Toolset*\bin\wix.exe` 顺序解析；缺失或版本不匹配时停止。`pwsh -NoProfile -File tools/test-windows-msi.ps1` 用临时假负载实际编译 MSI、反编译并核对文件摘要和身份（2026-12-18 本机 WiX 7.0.1 实测 35 个文件，229376 字节）。安装配置使用独立的 BlackEngine Tools 升级标识，目标为 `%LOCALAPPDATA%\Programs\BlackEngine`。开始菜单 **BlackEngine Studio** 的目标由 AppSearch `BE_PWSH` 解析，从安装目录启动同一份 `studio.ps1`。目标机器须安装 x64 PowerShell 7.7+：安装器同时搜索 `%ProgramFiles%\PowerShell\7\pwsh.exe` 与 Microsoft Store 别名 `%LOCALAPPDATA%\Microsoft\WindowsApps\pwsh.exe`，仅检查 `pwsh.exe` 是否存在。
- 两种形式都需在可写目录运行。播放、项目构建和导出的编译器与目标平台 SDK 需另备。项目保存在发行目录外。
- 2026-12-18 完整 `pwsh -NoProfile -File scripts\pack.ps1 -Msi` 实跑成功：构建 `blackengine.exe`/`blackengine-studio.exe`/`blackengine-mario.exe`/`BlackEngine-Editor.exe`/`blackengine-PM.exe`，生成 `dist/blackengine-0.4.0-preview.1-windows-x64.msi`（40,611,625 B，SHA256 `15575B91BA5A691521C4E9D45FA500A0A23A8A689DE17960959229175506C3E3`），并完成 WiX 反编译、身份/快捷方式和全部负载摘要校验。
- 2026-12-18 安装验收通过：根因是本机 PowerShell 为 Microsoft Store 包（`%LOCALAPPDATA%\Microsoft\WindowsApps\pwsh.exe`），旧 LaunchCondition 只搜索 `Program Files\PowerShell\7` 导致 1603。修复为 AppSearch 同时搜索两处并由 `[BE_PWSH]` 提供快捷方式目标后，`pwsh -NoProfile -File tools\test-windows-msi-install.ps1 -Msi dist/blackengine-0.4.0-preview.1-windows-x64.msi -AllowInstall` 输出 `{"ok":true,"installedFiles":2600,"install":0,"repair":0,"uninstall":0,"shortcutTarget":"C:\\Users\\14170\\AppData\\Local\\Microsoft\\WindowsApps\\pwsh.exe","version":"blackengine 0.4.0-preview.1","shortcutRemoved":true}`；脚本同时核验了快捷方式目标/参数/工作目录与实际安装后的 `blackengine.exe --mode version`，卸载后安装目录、开始菜单快捷方式、`HKCU\Software\neko233\BlackEngineTools` 与 Uninstall 项均已清除。尚未实测跨版本升级、从安装快捷方式启动可信工程与安装版 GUI 验收；当前仍是 per-user Tools MSI，不是系统级 per-machine 安装包。
- Windows Installer [按前三段比较版本](https://learn.microsoft.com/en-us/windows/win32/msi/productversion)。本工具的 `X.Y.Z-preview.N` 映射为 `X.Y.(Z×256+N)`，正式版取 N 为 255。X、Y、Z 限 0 到 255，预览号限 0 到 254。发行文件名保留原始版本。
- 另行验收时，分别从解压目录和安装快捷方式打开可信的临时 2D、3D 项目，检查窗口、字体、模板、素材目录和 PM。安装版另验升级、卸载、旧产品和用户项目保留。记录实测范围，勿将计划和 XML 校验计为安装验收。
