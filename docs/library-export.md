# 为 Wang 使用方导出源码

在仓库根目录运行。目标目录必须尚不存在，父目录需已存在。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 library export packages/wang-mmd ./MmdConsumer
```

命令输出一行 `be.library-export/1` JSON，列出 `entry` 和 `files`。它只生成本地目录。要让 Git 依赖使用方只取得库文件，应将此目录作为独立分发仓库的全部内容，使用干净历史中的新标签。现有开发标签和缓存不会改变。直接依赖开发仓库时，Git 的浅克隆仍可能取得该提交的测试、示例和美术资产。

## 导出范围

- 入口必须显式写在 `wang.toml` 的 `[package]` 内。保留原始清单和可达的 `src/**/*.wang`，保留子目录。内置模块由消费方的 Wang 提供。
- 支持单包清单的单行字段 `name`、`entry`、`version`、`description`、`authors`、`license` 与空 `[dependencies]`。拒绝独立锁、跨包路径和 Git 依赖，包括带标签且已锁定的依赖。Wang 的 portable 图不能验证外部 Git 来源。
- 仅自动保留根目录的 `LICENSE`、`NOTICE` 及其 `.txt`、`.md` 版本。需要数据时在输出目录后逐个传入相对路径，例如 `assets/Runtime.json resources/Atlas.png`。仅接受 `assets/`、`resources/`、`Resources/` 下的 PNG、WAV、OGG、JSON 和 TXT。请审核显式选中的文件内容和分发许可。
- 可达的开发目录、`.test.wang`、隐藏目录、链接、大小写冲突以及模型资源会中止导出。检测到 `@Test` 或可疑分隔符会拒绝整个源码文件，包括注释或字符串中的同类拼写。将测试移到未导入的独立测试文件。工具不会改写源码或判断无标记函数的用途。
- 每个清单至多 64 KiB，每个源码文件至多 4 MiB，每份附加文件至多 16 MiB。附加文件合计最多 64 个，总目录至多 64 MiB。临时目录在原子发布前再次验证图和清单。

## 本地验收

macOS arm64 的隔离测试只在受管临时目录运行 Git，临时设置 `WANG_HOME`，只允许 file 协议。将导出树作为独立仓库首次提交，打本地夹具标签 `v0.1.0`，在另一项目的 `wang.toml` 以 Git 文件 URL 和该标签引用。运行 `wang get --update`，逐项对比缓存工作树与 `files`，在 VM 和 native 中运行消费端测试，再以 `build-lib --target server` 生成临时 WBC 并用 `WbcModules.Inspect` 读取模块表。

| 用例 | Git 缓存文件 | WBC |
| --- | --- | --- |
| 直接依赖含测试的开发标签 | 10 个，含两份测试、示例及模型占位文件 | 在入口内含 `@Test` 时，3 模块、4 方法，编译器仍判完整 |
| 嵌套相对导入的干净库 | 5 个，含显式 JSON 与许可证 | 3 模块、3 方法，调用返回 42 |
| `wang-mmd` 干净库 | 4 个，清单及 Mmd、LegacyName、Cp932 | 6 模块、125 方法，消费端自备 PMX、PMD 夹具，均读到两个骨骼和 0.75 权重 |

测试还确认拒绝直接导入测试模块、内联测试、链接资源、GLB、将测试作为资源和覆盖已有目录。以上未访问远程主机，未发布任何版本。复验规划规则可运行以下命令。

```powershell
. ./scripts/guard.ps1
$w=Get-Wang
Invoke-BeProcess $w @('check','src/tools/LibraryExportCli.wang','--ownership') 60
Invoke-BeProcess $w @('test','tests/LibraryExport.test.wang','--strict') 60
Invoke-BeProcess $w @('test','tests/LibraryExport.test.wang','--strict','--native') 60
```
