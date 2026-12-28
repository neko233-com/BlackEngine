# Windows Full 根目录启动

Windows x64 Full 的 [分发计划](../../scripts/desktop-distribution.ps1) 把 `bootstrap/windows-x64/bin/Editor.exe` 同时复制到根目录 `BlackEngine-Editor.exe`。使用来自可信来源、完整解压的同一版文件。两个入口都从 EXE 的位置确定引擎根目录，首次打开会在用户目录下创建 `BlackEngine/Projects/Untitled`，再次打开沿用个人副本。工作目录不参与查找。

根目录入口在无参数启动时校验并转交规范入口。两个入口共用 `bootstrap/windows-x64/bin/fonts/` 下的 `NotoSansSC-Regular.ttf` 和 `NotoSerifSC-Regular.ttf`。Windows GUI 在进程内私有注册字体，无需写入系统字体目录。分发计划也包含两份许可文件。实际 Windows 字形显示仍待验证。

[启动代码](../src/InstalledStartup.wang) 仅对根目录副本增加以下核对。

- `distribution.json` 最大 1 MiB，`bootstrap/windows-x64/runtime.json` 最大 8 KiB。核对 Full、平台、版本、规范入口、运行时清单摘要和应用记录。
- 同一文件句柄完成类型、链接、身份、大小和 SHA-256 检查。逐块读取两份 EXE 和两份字体，共用 64 KiB 缓冲区。EXE 按清单精确字节数读取，上限 512 MiB。单个字体上限 128 MiB。摘要只检查本地文件一致性，发布者身份需要在执行前独立确认。
- 若提示恢复安装，先用原版完整包恢复文件，再打开 `bootstrap/windows-x64/bin/Editor.exe`。无需删除已有用户工程。不要从另一版本拼装文件。

## 无窗口验收

在仓根用当前 Wang Release 和锁定 GUI 执行元数据用例。

```powershell
. ./scripts/guard.ps1
. ./tools/resolve-gui.ps1
$w = Get-Wang
$null = Get-BeGuiRoot
Set-Location editor
Invoke-BeProcess $w @('check','tests/InstalledStartup.test.wang','--ownership') 90 -SlotWaitSeconds 30
Invoke-BeProcess $w @('test','tests/InstalledStartup.test.wang','--strict','-j','1') 80 -SlotWaitSeconds 30
Invoke-BeProcess $w @('test','tests/InstalledStartup.test.wang','--strict','--native','-j','1') 80 -SlotWaitSeconds 30
```

实际 Windows x64 验收另开一个仓根 PowerShell 进程，将 `$trustedFull` 指向与当前源码版本匹配的可信 Full 暂存树，将 `$expected` 设为构建方独立提供的 `distribution.json` SHA-256。

```powershell
pwsh -NoProfile -File ./editor/tests/InstalledStartupAlias.ps1 -TrustedFull $trustedFull -DistributionSha256 $expected
```

[验收脚本](../tests/InstalledStartupAlias.ps1) 先验证原树与清单，只在受管副本中使用隔离用户目录、空工具路径及 `--startup-check`。根入口首次创建工程，规范入口复用同一工程。分别改动两份字体和规范 EXE 的一个字节后，根入口应在写入用户目录前拒绝启动。损坏的 EXE 不会被执行。脚本不开窗、不安装软件。

当前 macOS ARM64 上已跑元数据的 VM、native、ownership，以及 Windows Full 计划的实际文件名和合成摘要。Windows 专用脚本仅验语法与平台拦截。Windows CNG、两处真实入口、字体加载、ZIP 解压和 MSI 快捷方式仍待 Windows 实测。现有计划未包含 MSIX。
