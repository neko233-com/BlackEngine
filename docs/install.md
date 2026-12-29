# 安装 BlackEngine

在[官方发布页](https://github.com/neko233-com/BlackEngine/releases)下载对应平台的安装包。Windows x64 可以双击 MSI，Apple Silicon Mac 可以打开 DMG，将 BlackEngine 拖入“应用程序”。安装预编译的编辑器无需开发工具。第一次启动时可选择最近项目或打开新项目。

| 平台 | 安装脚本 | 安装位置 |
| --- | --- | --- |
| Windows x64 | [install.ps1](../install.ps1) | 当前用户的 `%LOCALAPPDATA%\Programs\BlackEngine` |
| macOS arm64 | [install.sh](../install.sh) | `~/Applications/BlackEngine.app` |
| Linux x64 或 arm64，须有对应的 Full ZIP | [install.sh](../install.sh) | `~/.local/opt/BlackEngine` |

## 安装本地包

把脚本、原名安装包和同一发行版本的 `SHA256SUMS.txt` 放在一起。从可信渠道取得并核对脚本和摘要清单。下例在下载目录内运行。预览版必须指定本地安装包，核验通过后去掉 `-VerifyOnly` 或 `--verify-only` 即可安装。

Windows PowerShell 5.1 或 PowerShell 7

```powershell
.\install.ps1 -Package '.\blackengine-0.4.14-preview.1-windows-x64-Full.msi' -VerifyOnly
.\install.ps1 -Package '.\blackengine-0.4.14-preview.1-windows-x64-Full.msi'
```

macOS 终端

```sh
sh ./install.sh --package ./blackengine-0.4.14-preview.1-macos-arm64-Full.dmg --verify-only
sh ./install.sh --package ./blackengine-0.4.14-preview.1-macos-arm64-Full.dmg
```

清单在其他位置时，用 `-Checksums` 或 `--checksums` 指定文件路径。校验模式只比对安装包名称、版本和 SHA-256，不挂载映像、不调用系统安装程序。清单无对应条目、条目重复或摘要不符时都会停止。

## 外部安装器计划接口（wang-pc-installer）

`tools/installer.lock.json` 固定外部 `neko233-com/wang-pc-installer` 的精确提交；不 vendored、不跟随浮动分支、不执行安装或提权。`be installer manifest PAYLOAD --product blackengine.studio --version X.Y.Z --target macos-arm64 --entry BlackEngine.app/Contents/MacOS/BlackEngine --out FILE [--scope user|system]` 在明确给出的载荷目录中逐个哈希常规文件，生成 `wang-pc-installer-manifest/1` 规范清单（上限 512 文件）；`be installer verify FILE` 严格复解析校验。`be installer observations MANIFEST --out FILE [--kind missing|file]` 与 `be installer receipt REVISION MANIFEST --out FILE [--absent]` 生成外部计划器要求的规范观察与回执文本，交给外部 CLI 的只读 `manifest` 或显式 `--dry-run` 计划命令（可执行文件路径通过 `WANG_PC_INSTALLER` 指定）。上游当前仅提供清单与 dry-run 规划，不含实际安装执行器；外部 CLI 缺失或版本不匹配时显式报错，不静默跳过。

## 从稳定版安装

下载并检查适用脚本后，在脚本所在目录执行。脚本通过 HTTPS 获取官方最新稳定版清单，再下载该版本的安装包。需要固定稳定版时，追加 `-Version X.Y.Z` 或 `--version X.Y.Z`。如果该版本尚未提供目标平台的安装包，脚本会退出并说明原因。

```powershell
.\install.ps1
```

```sh
sh ./install.sh
```

## 更新与卸载

- 安装前先退出编辑器。脚本使用当前用户权限，不改 PATH，无需 `sudo`。工程请单独保存在安装目录之外。
- Windows 使用系统 MSI 的每用户升级和回滚功能。返回结果中的 `LogPath` 指向安装日志，`RebootRequired` 表示是否需要重启。可用 `-LogPath` 指定已有目录下尚未使用的 `.log` 路径。通过系统“已安装的应用”卸载。
- macOS 会校验应用签名、标识与版本。预览包可能只做了本地签名，系统仍会执行安全检查。通过“应用程序”中的 BlackEngine 启动，卸载时将应用移至废纸篓。
- macOS 和 Linux 可用 `--destination "$HOME/我的工具"` 指定安装父目录。脚本先在该目录下验证新副本，再将原安装移入 `BlackEngine-backup.*`，并打印备份位置。如需恢复，退出编辑器，移开当前安装，再将备份中的应用或目录移回。遇到同名无关目录会停止。
- Linux 的在线安装需要 `curl`，解压需要 Info-ZIP 的 `unzip`。从安装目录中的 `bootstrap/<target>/bin/Editor` 启动，删除独立安装目录即可卸载。
