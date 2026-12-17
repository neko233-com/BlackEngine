# 策划任务的分组验收

PM 对照策划清单和外部测试器给出的实测结果，按用例列出通过、失败和待验项。它只读取账本、项目验收清单和明确指定的结果文件。它不会执行任务描述、脚本或路径，不启动游戏，不更新任务状态、进度和交接字段。

**整份清单的通过条件是 `allReady=true`。** `ok=true` 表示请求可处理。带 `--group` 时，`ready=true` 只表示本组全部通过。清单以外的任务不参与验收，评审人应先确认计划覆盖了所有必要的策划要求。

## 从画布直接生成实测结果

使用[画布验收器](../../docs/canvas-testing.md)可在临时工程中按用例模拟点击、拖动、输入和属性断言。编译 PM 后，在仓库根目录运行 `pwsh -NoProfile -File ./pm/tests/canvas.ps1`。默认输出精简 JSON 和本地证据目录。需要复核时再打开对应截图。组内用例共享计划版本，各自从原始画布开始。图层排序支持验证父节点和同级序号。操作失败时，先读 case-N.json 中的 instruction、state.failedStep、state.reason 和 state.observed。追加 `-CanvasGpu` 可要求本机显卡绘制画布，设备和实际绘制次数见 state.render。窗口边框和文字仍由记录后端合成。

[Signal 验收步骤](../examples/signal.steps.tsv)可作为动态 UI 用例模板。运行 `pwsh -NoProfile -File ./pm/tests/canvas.ps1 -Signal`，先以 UID 选择按钮，再定位帧并检查颜色。Agent 可直接读取 state.samples 中的 tick、x、y、rgb。重新排序后仍用同一 UID，素材变化需要重新审核计划版本与参考纹理。

[原生输入分组](input.md)可进一步验证搜索框的选区、输入法预编辑、中文提交和窗口截图。每个用例使用独立的隐藏窗口，组内共用一次原生构建。

## 一次验收

在项目 `Editor/acceptance.tsv` 写入分组清单，任务 ID 必须已登记在 `Editor/production.tsv`。下例假定有一项名为 `menu` 的任务。分隔符是制表符，文件没有表头列名。第一行末列是本次被测的游戏构建版本。

```text
BEACCEPT1	build.2026.12.17
case	ui	menu	title	-9123456789012345678
case	flow	menu	start	-
```

以上帧摘要仅用于说明格式。实际清单应使用评审过的参考帧摘要，不能在看到本次结果后再把结果填作预期值。若用例没有固定参考帧可填 `-`，仍须提交外部实测结论和证据引用。

从仓库根目录用 PowerShell 7.7+ 执行。把 `$project` 设为已准备清单的项目目录。

```powershell
#requires -Version 7.7
$ErrorActionPreference = 'Stop'
. ./scripts/guard.ps1
$pm = (Get-Item -LiteralPath ./build/pm/blackengine-PM.exe).FullName
$project = (Get-Location).Path
$base = @('--project',$project,'--agent','--section','acceptance')
$plan = Invoke-BeProcess $pm $base 20 | ConvertFrom-Json
$plan | Select-Object version,revision,planRevision
$plan.pending
```

外部测试器在测试开始前保存这三个标识，确认运行的是指定构建，逐条执行计划中的用例，并把观察结果写成下文的 `BECHECK1`。不要在测试结束后按最新看板重新填写快照。期望结果更新或任务改版后须重新测试。

```powershell
$results = (Get-Item -LiteralPath ./evidence/run.tsv).FullName
$argsForReport = $base + @('--results',$results)
$ui = Invoke-BeProcess $pm ($argsForReport + @('--group','ui')) 20 | ConvertFrom-Json
$ui.failed
$ui.pending
$report = Invoke-BeProcess $pm $argsForReport 20 | ConvertFrom-Json
if (!$report.ok -or !$report.allReady) { throw '验收未通过，检查 failed、pending 和 stale' }
```

可加 `--out` 导出至尚不存在的本地 JSON 文件。禁止混用 `--pipe`、`--since`、任务字段筛选和分页。每次查询都要核对清单与结果，看板修订号不能代表这两个独立文件的变化。

## 两份 TSV

每份文件采用无 BOM 的 UTF-8，最多 65536 字节。可用 LF 或 CRLF，允许一个末尾换行。标识符和用例键区分大小写。版本、组和用例名长度 1 至 64，使用英文字母、数字、下划线、短横线和点，首字符须为字母或数字。任务 ID 还要符合看板规则并在当前看板中存在。

| 文档 | 行 | 按顺序排列的列 |
| --- | --- | --- |
| 项目清单 | 首行 | `BEACCEPT1`、`version` |
| 项目清单 | 1 至 256 条 | `case`、`group`、`task`、`caseId`、`expectedFrameHash` |
| 外测结果 | 首行 | `BECHECK1`、`version`、`revision`、`planRevision` |
| 外测结果 | 0 至 256 条 | `result`、`group`、`task`、`caseId`、`pass` 或 `fail`、`frame_hash`、`proof` |

- `revision` 是本次任务看板原文的 SHA-256，覆盖每项任务及其详情、前置关系和其他看板内容。`planRevision` 是验收清单原文的 SHA-256。两者均为 64 位小写十六进制，换行变化也会产生新摘要。
- `group + task + caseId` 唯一确定一条用例。相同用例名可以出现在不同分组。外测结果顺序不限。当前快照的未知、串组或重复结果会拒绝整份输入，包括不在当前筛选组内的记录。
- 帧摘要使用带符号 int64 的十进制文本，允许 −9223372036854775808 至 9223372036854775807。除 0 外不允许前导零，不写加号、负零或科学计数法。JSON 返回字符串以保留全部有效数字。无帧摘要时明确填 `-`。
- `proof` 为外部证据包中的相对引用，例如 `shots/title.png` 或 `logs/start.json`，不超过 240 个 ASCII 字符。路径以 `/` 分隔，各段以字母或数字开头，其他字符限字母、数字、点、下划线或短横线，末尾不可为点。空字符串和 `-` 都表示缺失证据，缺证据的通过声明不能放行。
- 省略 `--results` 时所有用例为待验。显式指定的文件无法读取、格式不符、清单为空或组不存在时，命令以退出码 2 返回错误。有效报告中的失败或待验仍属正常查询，调用方需读取布尔字段决定是否放行。

## 结果解释与边界

数组按清单顺序输出。每项只含任务 ID、用例、分组和相关的原因或证据，不带任务正文、备注或原始日志。限定组时只在顶层返回该组名。

| 分类 | 判断 |
| --- | --- |
| `passed` | 外测明确通过，有证据引用，若清单指定帧摘要则实际摘要必须一致 |
| `failed` | 外测失败 `failed`，或参考帧不一致 `frame_mismatch` |
| `pending` | 未测 `missing`、缺参考帧对应的实测值 `missing_frame`、缺证据引用 `missing_proof` 或快照过期 `stale` |

任一标识不匹配时，顶层 `stale` 为 `version`、`revision` 或 `plan`。所有旧结果都被忽略，本次清单全部待验。未设基于时间的有效期，版本号应唯一标识被测构建。PM 读取独立快照，不能冻结并发编辑，最终发布前应重新核对报告的三个标识。

PM 不访问 `proof` 指向的文件，不校验截图或日志内容，也不替测试器和构建产物做身份认证。外部系统负责保留真实制品、校验引用、确保结果与指定构建来自可信执行过程。帧摘要用于回归对比，不替代签名。

## 回归

[协议单元测试](../tests/acceptance.test.wang)和[命令行回归](../tests/acceptance.ps1)已接入 `pwsh -NoProfile -File ./pm/tests/verify.ps1`。单独验证命令行时，先执行 `pwsh -NoProfile -File ./pm/build.ps1`，再执行 `pwsh -NoProfile -File ./pm/tests/acceptance.ps1`。合成样本只用于协议回归，不可作为真实项目的验收结论。
