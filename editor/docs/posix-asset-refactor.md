# macOS 与 Linux 的 Project 资产重命名和移动

可从开发源码树或包含编辑器和资产脚本的桌面发行目录进入。请将 `<工程目录>` 替换为明确受信、含有 `blackengine.project.json` 的工程目录。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 editor <工程目录>
```

源码版在打开窗口前核验项目目录、当前 Get-Wang 编译器和锁定的 wang-gui。它使用严格所有权检查和原生增量构建，将私有字体暂存到本次可执行文件旁，并将子进程工作目录限定到指定工程。单独设置 `BLACKENGINE_PROJECT` 不会启动源码版窗口。macOS 需要可用的 AppKit 和 OpenGL 环境。Linux 源码启动器接受小端 x86_64 或 arm64，要求 [glibc statx](linux-statx.md)、X11、GLX、Xft 和有效的 `DISPLAY`。两个 Linux 架构均待本机验证。未提供原生 Wayland 后端。没有图形会话时可使用下方无窗口命令。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 editor inspect <工程目录> game
```

在 Project 面板选中文件，按 **F2** 后只输入新文件名。按 **Ctrl+Shift+M** 移动时输入完整的工程相对路径，如 `assets/人物 02/新 鲸.png`。工程应已具备有效的 GUID 旁车文件。当前命令沿用 [资产重构脚本](../../tools/asset-guid.ps1) 的引用检查，缺少元数据、名字冲突或目标非法时会拒绝操作。

## 运行边界

- [启动器](../../scripts/editor.ps1) 通过受管进程的 `-EditorShell` 只为子进程设置 `BLACKENGINE_PWSH`。来源为启动时实际使用的 pwsh 7 物理路径。请使用受信的引擎和启动器。直接运行 Editor 且缺少该路径时，编辑器会提示从 `be editor` 启动。
- [Host](../src/Host.wang) 拒绝相对路径、工程内的 pwsh 和带符号链接的路径。它通过独立参数传递选项，不搜索 PATH。重命名时先校验同目录完整路径，再将新文件名放在一个 `-Target:<文件名>` 参数中，保留开头的短横线、中文及空格。Windows 继续走原有 Job 和进程入口。
- 同一工作区只接受一个在途操作。Wang 的后台任务运行 `Sys.Exec`，UI 轮询任务状态，结束时一次性读取退出码、标准输出和错误。Console 显示有界文本。操作期间 Stop 不会终止脚本。正常关闭请求留到收取结果后再交给原来的未保存检查。
- 归并输出在脚本退出后可用。当前没有实时日志和独立子进程取消句柄。子进程卡住会延后关闭，外部强杀、崩溃和断电不受正常关窗保护。

## 无窗口复验

在开发仓库根目录，使用已锁定的 GUI 依赖与当前 Release 编译器。

```powershell
pwsh -NoProfile -File ./editor/tests/source_project.ps1
pwsh -NoProfile -File ./editor/tests/posix_refactor.ps1 -Vm
pwsh -NoProfile -File ./editor/tests/posix_refactor.ps1
```

[源码启动检查](../tests/source_project.ps1) 在 macOS 上复现了旧入口统一拒绝交互模式的问题。更新后，缺少清单的目录与隐式工程都在开窗前被拒绝。对含中文和空格的临时 demo2d 工程，实际运行同一构建的 `--inspect game`，读取 `game.settings.json`，前后 SHA-256 一致。

[探针](../tests/PosixRefactor.wang) 模拟 Project 活动行及输入框键值，使用真实的 `BeginRename`、`BeginMove`、`PromptKey` 和 `PromptSubmit`，然后调用 Host 和资产脚本。每次仅写入带归属标记的临时工程，核对两个文件内容、GUID 与清单引用，再由 `verify` 检查旁车文件。

macOS 的初始原生测试在提交重命名时返回 `asset launch rejected: rename`。修复后，VM 与 native 均通过 289 个 UTF-16 单元的相对路径、重命名为 `-新 鲸.png`、跨目录移动、目标冲突原样保留。每轮还验证三种无效 pwsh 来源，三次在途重复提交拒绝、Stop 保护和关窗请求仅回放一次。正例带 `-EditorShell`，父进程故意传入工程内的假路径，断言真实运行仅覆盖子进程的变量。Host 的严格单元测试两端均为 5/5。

本次没有打开窗口。实体键盘、系统关窗事件、Linux 本机和 Windows 原生 Job 回归仍待验证。
