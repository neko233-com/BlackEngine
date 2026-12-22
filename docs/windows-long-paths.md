# Windows 长路径

工程内继续使用 `assets/...` 和 `src/...` 形式的相对路径。无需在工程文件、资源引用或命令参数中写入 `\\?\`。路径长度按 UTF-16 代码单元计算，目录分隔符也占一个单元。例如一个基本汉字占一个单元，🌿 占两个。

## 路径预算

| 入口 | 工程相对路径 | 最后一个文件名 | 用途 |
| --- | ---: | ---: | --- |
| Editor 普通路径 | 4096 | 255 | 每个目录名也最多 255 |
| [GUID 资产](asset-guid.md) | 4091 | 250 | 为 `.meta` 预留 5 个单元 |
| [审核映射](asset-audit.md)中的原件 | 4090 | 249 | 为扩展名前的 `_audit` 预留 6 个单元 |
| [模块源码](../src/tools/ModulePolicy.wang) | 4096 | 255 | 仅允许 `src/` 下的 `.wang` 文件 |

这些上限针对各自的输入。若相邻的审核替代文件也要注册 GUID，原件需同时留出两个后缀的空间，即相对路径不超过 4085，文件名不超过 244。目录清单、包格式、文件系统及外部工具可以有更小的限制。模块路径只接受 ASCII 字母、数字、下划线、短横线和点，拒绝隐藏段、尾点、连续两点和设备名。暂存时 `src/` 改为 `src/project/`，还要为暂存根和增加的目录留出空间。

[ProjectPaths.wang](../editor/src/ProjectPaths.wang) 的 `Fits` 计算相对路径和后缀预算。调用方继续检查根目录、扩展名、设备名和链接。Windows 文件操作在校验后用 `Local` 把本地盘符绝对路径转换为宽字符 API 使用的扩展路径，`Search` 为枚举通配符保留空间。转换后的绝对路径最多 32766 个 UTF-16 单元，另留字符串终止符。底层 `Extended` 也能转换普通 UNC 路径，工程编辑和脚本 IDE 入口仍限本地盘符。临时写入使用同目录的短文件名。

## 编辑器重命名与移动

用 `pwsh -NoProfile -File ./tools/be.ps1 editor $project` 打开有 GUID 侧车的工程。在 Project 中选中资产，按 **F2** 仅输入带扩展名的新文件名，按 **Ctrl+Shift+M** 移动时输入完整的工程相对目标路径。[Browser](../editor/src/Browser.wang) 将目标解析为完整相对路径交给 [Workspace](../editor/src/Workspace.wang)。[Host.AssetRefactor](../editor/src/Host.wang) 复核目标与侧车预算。重命名须在同一目录内，只传新文件名，移动则保留 `assets/...`。

Windows 通过 `ScriptTask` 与原生 Job 启动脚本。[macOS 和 Linux](../editor/docs/posix-asset-refactor.md) 的资产操作走独立后台任务。启动器用 `-EditorShell` 单独给子进程传入真实 pwsh 路径，拒绝项目内程序、相对路径和符号链接。一次只能进行一项操作，完成后才处理挂起的关窗请求。Linux 源码入口允许小端 x86_64 和 arm64，需 [glibc statx](../editor/docs/linux-statx.md) 和可用的 X11/GLX 环境。

也可停止编辑后从引擎仓或含 GUID 工具的桌面目录执行以下命令。`$project` 为工程根。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 asset rename $project 'assets/模型 01/旧 鲸.pmx' '白 鲸.pmx'
pwsh -NoProfile -File ./tools/be.ps1 asset move $project 'assets/模型 01/白 鲸.pmx' 'assets/模型 02/白 鲸.pmx'
```

## 构建与分发

[应用清单](../tools/windows/BlackEngine.manifest) 声明 `longPathAware=true`，以普通 `asInvoker` 权限运行。构建过程不会修改系统长路径策略。各程序的处理发生在发布摘要生成和签名前。

| 程序 | 构建方式 |
| --- | --- |
| Windows Player、Live 预览和模板 Game.exe | [Player](../tools/windows/build.ps1) 与 [模板](../tools/demo-player/build.ps1) 通过已有 SDK 资源步骤嵌入类型 24、编号 1 的清单。链接时关闭自动生成的第二份清单。Windows Full 的[创作工具清单](../scripts/windows-authoring.txt)包含这份 XML。 |
| 编辑器、桌面演示与工具中的 Wang 原生程序 | [桌面分发](../scripts/desktop-distribution.ps1)和[独立编辑器构建](../editor/tools/native-editor.ps1)调用[资源步骤](../tools/windows/long-path.ps1)。[Wang 工具](../tools/windows/LongPath.wang)在临时副本上写入资源并逐字节读回。验证成功才替换构建输出并重算 SHA-256。 |
| 外部 Wang 编译器、[WangFetch](plugin-downloader.md) 和 VM 版 `blackengine-studio.exe` | 这些程序不进入上述资源写入步骤。各自的文件名限制和长路径能力需分别验证。 |

资源步骤只处理适用的 Windows x64 原生程序。已有资源表、签名、校验和或末尾附加载荷会阻止写入。日常直接执行 `wang build-bin`、命中构建缓存或另行复制源码都不会自动触发分发步骤。请在对应出包入口复验，不要修改已安装的程序。

### 桌面文件清单

先在引擎仓根检查目标计划。计划可跨平台读取，实际暂存和复核需要相应本机宿主。

```powershell
pwsh -NoProfile -File ./tools/desktop-distribution.ps1 -Action Plan -Target windows-x64 -Profile Core
pwsh -NoProfile -File ./tools/desktop-distribution.ps1 -Action Plan -Target windows-x64 -Profile Full
pwsh -NoProfile -File ./tools/test-desktop-distribution.ps1
```

[桌面计划检查](../tools/test-desktop-distribution.ps1)覆盖 `windows-x64`、`macos-arm64`、`linux-x64`。Core 和 Full 共用 `tools/asset-guid.ps1`、`tools/asset-guid-map.ps1` 以及图和场景读取工具。Windows x64 Full 另带创作工具，包括材质层解析、纹理烘焙和 Player 应用清单。Full 默认加入模型工具和插件下载器，两项可以单独裁剪。macOS M4 的临时 Full 样本为 122 个文件、8 个预编译应用，空 PATH 下两次无窗口启动检查复用同一 Demo3D 工程。Windows Full 还需额外文件，实际数量以目标计划为准。

## 复验

在仓库根目录用 pwsh 7.7 按改动范围选择命令。前两项检查源码与计划，后两项只操作临时工程。

```powershell
pwsh -NoProfile -File ./tools/windows/test-long-path.ps1
pwsh -NoProfile -File ./tools/test-windows-release.ps1 -Source
pwsh -NoProfile -File ./tools/test-long-paths.ps1
pwsh -NoProfile -File ./tools/test-vfx-graph.ps1
```

在 macOS 或 Linux 上复验 Project 提交到资产脚本的链路，先确认已有锁定的 GUI 依赖。从引擎仓根运行无窗口探针。

```powershell
pwsh -NoProfile -File ./editor/tests/source_project.ps1
pwsh -NoProfile -File ./editor/tests/posix_refactor.ps1 -Vm
pwsh -NoProfile -File ./editor/tests/posix_refactor.ps1
```

单独复验编辑器的路径预算、GUID 和布局文件时，按以下方式隔离两个后端。若只需检查 F2 参数，把 `$unit` 换为 `tests/Host.test.wang`。

```powershell
. ./scripts/guard.ps1
. ./tools/resolve-gui.ps1
$null = Get-BeGuiRoot
$wang = Get-Wang
$run = New-BeRunCache
$previous = $env:WANG_SANDBOX
Push-Location -LiteralPath ./editor
try {
    $unit = 'tests/ProjectPaths.test.wang'
    foreach ($mode in 'vm','native') {
        $env:WANG_SANDBOX = [IO.Directory]::CreateDirectory("$($run.FullName)/$mode").FullName
        $options = @('test',$unit,'--strict','-j','1')
        if ($mode -eq 'native') { $options += '--native' }
        Invoke-BeProcess $wang $options 155 -SlotWaitSeconds 30
    }
} finally {
    $env:WANG_SANDBOX = $previous
    Pop-Location
    Close-BeRunCache $run
}
```

macOS Apple M4 的增量结果如下。

| 入口 | 实测结果 |
| --- | --- |
| [编辑器路径与脚本 IDE](../editor/tests/ProjectPaths.test.wang) | 正式 Release SHA-256 `CAFCDCD16411B80B2925297D5DED715DB27803858A34C16E21096C6CD05727AA`，严格 VM 和 native 各 5/5。覆盖深层脚本路径、4096 单元含侧车边界、Windows 命名空间校验、真实移动时侧车缺失与恢复、深目录布局文件禁止覆盖。 |
| [Host](../editor/tests/Host.test.wang) 与 [Project 重命名和移动](../editor/tests/PosixRefactor.wang) | Host 严格 VM 和 native 各 5/5。独立无窗口探针在两端模拟活动行及输入框，实际调用资产脚本。289 单元相对路径改名为 `-新 鲸.png` 后移动，两个 GUID 和清单引用正确，冲突保留原件。另验证三种无效 pwsh 来源、重复提交拒绝及关窗延后。 |
| [GUID 命令行](../tools/test-long-paths.ps1) | 相对路径 587、含工程根的侧车完整路径 711、侧车单段 255 个 UTF-16 单元。改名及仅改变大小写后 GUID 不变，场景解析找到新文件。超长侧车、设备名及目录穿越共 8 项被拒绝，原资产和侧车保留。完整路径长度随临时目录变化。 |
| [VFX 深目录](../tools/test-vfx-graph.ps1) | 在包含中文、空格和三个 90 字符目录的路径下，`Hit` 事件模拟 12 tick。粒子数从 42 改为 20，预览与应用后回读一致，GUID 保持不变。拒绝 11 项，包括无效编辑、链接、错误路径和旧摘要。 |
| 其他边界 | 清单与 PE 输入检查在 VM 和 native 各通过 2 项，`ModulePolicy.DeepModules` 各通过 1 项，审核映射各通过 7 项。 |

### 底层文件接口与平台边界

以下是此前 Wang Release `34E52858…` 在 macOS 27.3 上的记录，独立于上表新 Release 的五个编辑器路径用例。

- [Host 元数据探针](../editor/docs/linux-statx.md) 在 VM 和 native 上验证了 Linux 合成记录，以及真实 macOS 目录的类型、链接数、文件身份、时间和游标。Linux x64 和 arm64 的实际系统调用、窗口与工程操作仍待测。
- 兄弟 Wang 仓的 `crates/wang-core/stdlib/tests/fs/BoundedPathProbe.wang` 在 VM 和 native 上通过 `--atomic-limit`、`--local` 和 `--special`。覆盖 255 单元文件名替换、29 层 32 项有序遍历、复制改名、流定位、锁、临时目录、0 到 1 MiB 限长读取、链接和 FIFO 拒绝。三项底层限读测试通过。复验见 `../wang/openspec/changes/desktop-bounded-files/verification.md`。
- Windows 交叉链接仅确认 211,968 字节的 PE 生成成功。仍需在 Windows 上执行 `--long`、`--windows-root` 与 `--windows-link`，分别检查超 1024 字节路径、独立沙箱根及相对目录链接。系统不允许建立链接时记录诊断，保持该项未验证。详见 `../wang/openspec/changes/preserve-desktop-file-operations/verification.md`。

### Windows 实机复验

在 Windows x64 构建机上单独运行下面的命令。它会检查两次构建的清单结果、读回和冲突保护，并从新建的程序通过普通 `CreateFileW` 路径读取超过 300 个单元的中文路径。该命令不更改注册表。

```powershell
pwsh -NoProfile -File ./tools/windows/test-long-path.ps1 -Native
```

**Windows 实机未验证。** 仍需实际运行上述命令，检查目标机器的长路径策略，再分别验证 Editor、Player 和模板程序。macOS 的文件操作及交叉生成的 PE 头部检查不能证明 Windows 上的清单写入或长路径访问已经成功。
