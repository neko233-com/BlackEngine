# 本地 IDE 适配验收

## TDD 记录

本机 macOS，使用兄弟 Wang 的 `target/debug/wang`，经 `scripts/guard.ps1` 的 `Invoke-BeProcess` 限时运行。只测 [三个包](../../../packages/BlackEngine-IDE-Common/README.md)、读取样例和临时工程。

1. 先写两包的 `WindowsLaunchDoesNotSplitUnicodeOrBlankCharacters`，固定中文、空格、12 行 5 列。完成公共校验但尚未生成参数时，两个 VM 套件各 1 成功、1 失败。OpenIdea 第 10 行得到 0、预期 5，VSCode 第 10 行得到 0、预期 2。各包的非法输入用例已通过。
2. 按 [OpenIDEA 命令行](https://openidea.sh/en/reference/cli) 和 [VS Code 命令行](https://code.visualstudio.com/docs/configure/command-line) 生成独立参数，原用例各 2/2。随后加入编译器检查、列号转换和进程任务测试，确认缺少 Check、Position、Tasks，再实现并补多行和候选场景。
3. 跨包相对源码导入可通过单测，但 `package-graph` 返回 `E_PACKAGE_GRAPH_LOAD`。改为各适配器单独声明 `ide_common` 相邻路径依赖后，三个包的实际入口均返回 `ok:true`。在带中文和空格的受管临时工程中，将两份 README 示例放进两个模块，主模块同时调用，10 模块所有权检查通过，VM 确认两个精确文件位置。

| 测试文件 | 所有权检查模块数 | 严格 VM | 严格 native |
|---|---:|---:|---:|
| Common.test.wang | 4 | 4/4 | 4/4 |
| OpenIdea.test.wang | 6 | 4/4 | 4/4 |
| VSCode.test.wang | 6 | 5/5 | 5/5 |

## 工程读回

[Probe.wang](../../../packages/BlackEngine-IDE-VSCode/tests/Probe.wang) 通过 7 模块所有权检查。Wang 沙盒内的文件查询对 /Applications 和两个兄弟目录返回 SandboxViolation。未变更权限。宿主先只读核验本机三个程序，再把已安装候选传给 SelectInstalled。以下命令从 BlackEngine 根目录运行。

```powershell
. ./scripts/guard.ps1
$compiler=(Resolve-Path ../wang/target/debug/wang).Path
$code='/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code'
$lsp=(Resolve-Path ../wang-LSP/target/release/wang-lsp).Path
foreach($tool in @($compiler,$code,$lsp)){
    $file=Get-Item -LiteralPath $tool -ErrorAction Stop
    if($file.PSIsContainer -or $file.LinkTarget -or !($file.UnixFileMode -band [IO.UnixFileMode]::UserExecute)){throw "unexpected tool candidate"}
}
$probe='packages/BlackEngine-IDE-VSCode/tests/Probe.wang'
Invoke-BeProcess $compiler @('check',$probe,'--ownership') 30
foreach($name in 'ChronoArena','ModuleGarden'){
    $root=(Resolve-Path "examples/$name").Path
    $path=if($name -eq 'ChronoArena'){'src/main.wang'}else{'src/gameplay.wang'}
    Invoke-BeProcess $compiler @('run',$probe,'--',$root,$path,$code,$compiler,$lsp) 35
}
```

实际结果包含 ChronoArena 的 `src/main.wang:1:1`、ModuleGarden 的 `src/gameplay.wang:1:1` 和各自的 process 任务对象。没有写入 .vscode 或触发任务。

另外创建受管临时 `白夜 Demo/src/动作 AI.wang`，以 `fn Main(){let label="🌟";let n:int64="oops";}` 触发 Wang 的类型错误。把真实 `check FILE --ownership --json` 报告作为 Probe 的第六个参数，核对字节起点 39、标量列 37 和 VS Code 目标 `:1:38`。临时目录已通过 Close-BeRunCache 释放。

未安装或打开 OpenIDEA、未打开 VS Code、未启动 wang-lsp。未验证窗口光标、OpenIDEA 对非 BMP 字符的列单位、插件、LSP 握手、Windows 和 Linux 实机。
