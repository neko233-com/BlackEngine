# IDE 导航、诊断定位与任务预览

从 BlackEngine 根目录执行。项目路径可以是绝对路径或当前目录下的相对路径。文档相对项目根目录，用正斜线分隔。工具传已安装程序的真实绝对路径。空格和中文按照一个参数传递。

```powershell
. ./scripts/guard.ps1
$compiler=Get-Wang
$code='/Applications/Visual Studio Code.app/Contents/MacOS/Code'
pwsh -NoProfile -File ./tools/be.ps1 ide vscode examples/ChronoArena src/main.wang $code 12 5
pwsh -NoProfile -File ./tools/be.ps1 ide tasks examples/ChronoArena src/main.wang $compiler
```

也可以通过 `& ./tools/ide.ps1 -Tokens @('vscode','examples/ChronoArena','src/main.wang',$code,'12','5')` 直接调用。Windows 请传 `Code.exe` 或 `Code - Insiders.exe`。有 OpenIDEA 时使用 `ide openidea PROJECT SCRIPT EXE [LINE [COLUMN]]`，程序名为 `openidea` 或 `openidea.exe`。

## 从诊断定位到源文件

用 `wang check SOURCE --ownership --json` 生成 `wang-check/1` 报告。将 JSON 保存在项目内，例如 `build/check.json`。下面两行先预览第一条诊断，再显式启动 IDE。只有希望启动所选程序时才执行第二行。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 ide vscode examples/ChronoArena src/main.wang $code --diagnostic build/check.json
pwsh -NoProfile -File ./tools/be.ps1 ide open vscode examples/ChronoArena src/main.wang $code --diagnostic build/check.json 1
```

两种 IDE 均支持 `ide [open] vscode|openidea PROJECT SCRIPT EXE [LINE [COLUMN] | --diagnostic REPORT.json [INDEX]]`。报告路径相对项目根目录。诊断序号从 1 开始，默认选第一条。源文件必须是项目内的 Wang 文件，最大 8 MiB。报告限 2 MiB、32 层和 65536 个 JSON 词元。文件名、字节偏移、行号与 Unicode 标量列必须同当前文档一致。VS Code 使用换算后的 UTF-16 列，OpenIDEA 使用原列。若编辑后这些值碰巧未变，定位检查无法识别内容变化，请重新生成报告。

## 返回值

- `vscode` 和 `openidea` 输出一行 JSON，包括 `ok,error,exe,document,args`。行和列从 1 开始，各自默认 1。只接受至多十位的十进制数字，最大 2147483647。调用方直接提供所选 IDE 约定的列。VS Code 的参数为 `["--goto","文档:行:列"]`，OpenIDEA 使用独立的 `--line`、`--column` 及文档参数。
- `open` 以程序所在目录为工作目录，通过参数数组启动预览中的程序。成功返回中另有 `started:true` 和 `pid`。若进程在 200 毫秒内以非零状态退出，命令报错。启动结果无法确认最终窗口、光标或后续退出状态。
- `tasks PROJECT SCRIPT WANG_EXE` 返回包含 `version` 和 `tasks` 的对象。唯一任务类型为 `process`，参数为 `check`、绝对 Wang 文档路径、`--ownership`、`--json`。该命令不接受行列号。
- 宿主或 Wang 程序拒绝请求时，标准输出为 `{"ok":false,"error":"…"}`，无可执行参数，并抛出错误以供上层命令返回失败。不要把 JSON 参数拼成 shell 字符串。

## 范围

宿主核对文件、目录、工具以及父路径，拒绝不存在的路径、链接、目录穿越和空程序。Unix 还检查所有者可执行位。启动前复核文件状态，拒绝脚本，要求原生二进制文件头。macOS 可选择应用包内的 `Contents/MacOS/Code`，Linux 请选实际的 `code` 可执行文件。原有 `bin/code` 脚本可继续用于预览。调用者必须选择受信的安装位置，文件名、文件头和权限不能证明发布者身份。宿主不执行返回的任务，不写入项目配置，不修改沙盒权限。

Wang 入口在已选项目目录运行，读取最大 256 KiB 的 `blackengine.project.json`。诊断模式还读取指定的源文件和报告。清单标记、文档白名单和工具名称沿用 [Common](../../packages/BlackEngine-IDE-Common/README.md)。导航和任务分别调用 [OpenIDEA](../../packages/BlackEngine-IDE-OpenIdea/README.md) 与 [VS Code](../../packages/BlackEngine-IDE-VSCode/README.md) 包。实际导出的工具必须位于目标项目之外。宿主在 `tools/ide` 构建本地命令，以仓库根目录界定可缓存文件。通用缓存使用 `wang symbols` 返回的真实模块路径，分别校验两个包的 `Arguments.wang`，并跟踪各级清单与锁文件。无法完整解析时跳过缓存。

## 局部验收

```powershell
. ./scripts/guard.ps1
$w=Get-Wang
$cache=Join-Path $PWD 'build/native-tests'
Push-Location tools/ide
try {
    Invoke-BeProcess $w @('check','.','--ownership') 50
    Invoke-BeProcess $w @('check','tests/Dispatch.test.wang','--ownership') 50
    Invoke-BeProcess $w @('test','tests/Dispatch.test.wang','--strict') 90
    Invoke-BeProcess $w @('test','tests/Dispatch.test.wang','--strict','--wbc') 90
    Invoke-BeProcess $w @('test','tests/Dispatch.test.wang','--strict','--native','--native-cache-dir',$cache) 90
} finally { Pop-Location }
pwsh -NoProfile -File ./tools/test-ide.ps1 -Code $code
```

macOS 上，入口和测试分别通过 9 个模块的所有权检查，VM 与 native 各通过 4 个用例。实际 VS Code 文件和本地 Wang 编译器的预览通过，覆盖 ChronoArena 与临时工程 `白夜 Demo/src/潮汐 AI.wang`。四次显式打开仅启动临时 Wang 参数记录程序。真实编译错误位于第 2 行第 19 列，前面的 🌟 使 VS Code 接收第 20 列。越界序号、跨文件报告、失效位置、项目内工具、非法程序、文件链接与目录链接均被拒绝。临时工程和记录程序随测试释放。

本机未发现 OpenIDEA 安装。已安装时可加 `-OpenIdea` 传真实程序路径用于预览。未启动 GUI，未验证实际光标、任务执行、Windows 或 Linux 宿主。
