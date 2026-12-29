# BlackEngine IDE · OpenIDEA

[OpenIDEA 官方 CLI](https://openidea.sh/en/reference/cli) 接受紧随行列选项的文件名。适配器生成一个绝对文件和一基行列，不发送项目目录。Windows 使用 [原生 openidea.exe](https://openidea.sh/en/guide/install)，避免执行 shell 包装脚本。macOS 和 Linux 使用经宿主核验的 openidea 启动程序。对 macOS 安装的符号链接先由宿主核验实际目标。

```toml
[dependencies]
openidea = { path = "../packages/BlackEngine-IDE-OpenIdea" }
```

```wang
import openidea;
@Version("1")

pub fn Target(root:string,manifest:string,exe:string)->List<string>{
    const plan=openidea.Plan(root,manifest,"src/角色 AI.wang",exe,12,5);
    if(!plan.ok){Panic(plan.error);}
    return plan.args;
}
```

以上调用的参数顺序为 `["--line","12","--column","5","/Demo/src/角色 AI.wang"]`。执行时使用同一计划的 `exe` 与 `args`。例中根目录为 `/Demo`，实际工程中按清单所在目录调整依赖路径。

- `Discover(root,candidates)` 用于沙盒内的候选。外部工具由宿主验证后用 `SelectInstalled(root,candidates)` 筛选。
- `Diagnostic(root,manifest,path,exe,report,index,source)` 只定位已选文档，沿用 Wang 一基标量列。官方文档明确一基，非 BMP 字符的实际光标行为尚未在 OpenIDEA 验证。
- `src/Arguments.wang` 可供已有可信宿主在完成文件与工具校验后调用 `Build(document,line,column)`，无包依赖。

[Wang 官方编辑器集成](https://github.com/neko233-com/wang/blob/main/docs/editor-plugins.md) 将 OpenIDEA 的独立 Wasm 组件作为 `.oiplugin` 交付，涉及高亮、单文档导航、局部重命名和格式化。本包只提供宿主调用与诊断定位。未安装插件、未验证实际窗口、未将 IntelliJ IDEA 或 Rider 当作 OpenIDEA。

[宿主边界及复验命令](../BlackEngine-IDE-Common/README.md)
