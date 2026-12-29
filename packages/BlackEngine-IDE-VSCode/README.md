# BlackEngine IDE · VS Code

按 [VS Code 官方 CLI](https://code.visualstudio.com/docs/configure/command-line) 生成一份单文件导航计划。Windows 选择经确认的 Code.exe 或 Code - Insiders.exe，macOS、Linux 选择 code 或 code-insiders。调用方提供真实工程标记内容、受信绝对路径和一基行列。

```toml
[dependencies]
vscode = { path = "../packages/BlackEngine-IDE-VSCode" }
```

```wang
import vscode;
@Version("1")

pub fn Target(root:string,manifest:string,exe:string)->List<string>{
    const plan=vscode.Plan(root,manifest,"src/手牌 UI.wang",exe,12,5);
    if(!plan.ok){Panic(plan.error);}
    return plan.args;
}
```

例中根目录为 `/Demo` 时，参数为 `["--goto","/Demo/src/手牌 UI.wang:12:5"]`。执行时使用同一计划的 `exe` 与 `args`。实际工程中按清单所在目录调整依赖路径。

- `Discover(root,candidates)` 检查沙盒内的受信候选。外部工具由宿主验证后用 `SelectInstalled(root,candidates)` 筛选。
- `Diagnostic(root,manifest,path,exe,report,index,source)` 以 [Wang 检查报告](https://github.com/neko233-com/wang/blob/main/docs/query-diagnostics.md) 的 UTF-8 字节位置核对一基标量列，转成 VS Code 的 UTF-16 列。拒绝跨文件重定向。
- `Tasks(root,manifest,path,compiler)` 的结果含 `ok`、`error` 和 `value:json`。成功时 `value` 为 [tasks.json 2.0 的 process 任务](https://code.visualstudio.com/docs/debugtest/tasks)，固定检查选中的 Wang 文件，绝对路径和参数分开，拒绝编辑器变量替换标记。不写工作区文件。任务输出是 JSON，未注册终端问题匹配器。
- `src/Arguments.wang` 可供已有可信宿主在完成文件和工具校验后调用 `Build(document,line,column)`，无包依赖。
- [独立 Wang LSP 客户端](https://github.com/neko233-com/wang-LSP/tree/main/clients/vscode) 和 [Wang VSIX](https://github.com/neko233-com/wang-vscode) 由各自项目维护。本包不安装插件或写入用户设置。

[宿主边界及复验命令](../BlackEngine-IDE-Common/README.md)
