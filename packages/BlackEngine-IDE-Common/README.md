# BlackEngine IDE 公共接口

`blackengine-ide-common` 供 [OpenIDEA](../BlackEngine-IDE-OpenIdea/README.md) 与 [VS Code](../BlackEngine-IDE-VSCode/README.md) 按路径依赖。保留三个同级目录。没有 Git 标签依赖或 IDE 插件安装步骤。

## 宿主契约

- `Project(manifest)` 只读取传入的 JSON 文本，要求 `blackengine.project/1`，且 `entry` 或 `gameplay` 至少有一个指向 `src/*.wang`。存在的两项都须合法。拒绝重复顶层键、超过 256 KiB 或深度 32 的输入。项目识别不代替工程模板、场景和源码完整性校验。
- `Document(root,path)` 接受绝对 POSIX 目录或盘符目录。项目内相对路径统一用正斜杠，沿用 ScriptIde 的 src、assets、Editor 和根部设置文件范围。拒绝点段、隐藏文档、控制字符和带冒号的文件名。失败返回空串。
- `Launch` 的字段为 `ok`、`error`、`exe`、`document`、`args:List<string>`。宿主逐项传参，避免 shell 拼接。失败时 `exe` 和 `args` 均为空。
- `Discover(root,candidates,kind)` 逐项检查受信候选的路径与名称，并用 `Sys.FsStat(path,false)` 查询沙盒内普通文件。找不到时返回空串。沙盒外由宿主核验已安装的程序后，传入 `SelectInstalled(root,candidates,kind)` 做同样的路径和名称筛选。可选种类为 `openidea`、`vscode`、`wang`、`wang-lsp`。不扫描 PATH 或读取项目设置里的工具路径。
- `Check(root,manifest,path,compiler)` 产生 `wang check FILE --ownership --json`。传入编译器报告和对应版本的源文本后，`Position(absoluteDocument,report,index,source)` 按零基诊断索引校验 `wang-check/1`、文件名、行列和字节起点。接受至多 8 MiB 源码。结果保留一基 `line`、Wang Unicode 标量 `column` 和 UTF-16 `utf16`。文件无定位、起点在 UTF-8 字符内部或行列与起点不符时拒绝。宿主仍需保证报告与源文本属于同一版本。
- `LanguageServer(root,exe)` 只产生独立 [wang-LSP](https://github.com/neko233-com/wang-LSP) 的 `wang-lsp --stdio` 启动计划。未启服务，未测编辑器握手。

宿主须确认工程标记、文档和工具来自受信位置，重新检查真实路径、链接、文件类型及执行权限。词法校验无法识别文件别名和并发替换。只将已授权的计划交给宿主进程 API，项目文件不能选择工具。

## 定向复验

从 BlackEngine 根目录执行。每个包可以独立执行检查。版本、平台及 RED 记录见 [验收记录](../../openspec/changes/ide-integrations/evidence.md)。

```powershell
. ./scripts/guard.ps1
$compiler=(Resolve-Path ../wang/target/debug/wang).Path
foreach($name in 'Common','OpenIdea','VSCode'){
    $root="packages/BlackEngine-IDE-$name"
    $test="$root/tests/$name.test.wang"
    Invoke-BeProcess $compiler @('package-graph',"$root/src/$name.wang",'--json') 30
    Invoke-BeProcess $compiler @('check',$test,'--ownership') 30
    Invoke-BeProcess $compiler @('test',$test,'--strict','-j','1') 75
    Invoke-BeProcess $compiler @('test',$test,'--strict','--native','-j','1') 75
}
```
