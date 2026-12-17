# Studio 原生输入分组验收

`pm/input.ps1` 把 Studio 的文本、指针和分隔条回放接到 [PM 分组验收](acceptance.md)。每组只编译一次 Studio 原生程序，每例使用独立工作目录和新的 1920×1080 隐藏窗口。录入、按键和指针事件只发给本次 Studio 实例。输入法用例直接提供预编辑和提交事件，不能证明某款系统输入法的候选窗口表现。脚本不运行游戏、项目代码或任务中的命令，不修改看板、进度或验收清单。

## 准备与审核

在 Windows x64 仓库根目录用 pwsh 7.7+。先构建 PM，单独计算审核版本。`-VersionOnly` 只校验步骤并输出原始 TSV 的小写 SHA-256，不依赖已编译的 PM，也不会编译或启动 Studio。

```powershell
pwsh -NoProfile -File ./pm/build.ps1
$steps = './pm/examples/input.steps.tsv'
$version = pwsh -NoProfile -File ./pm/input.ps1 -Steps $steps -VersionOnly
if ($LASTEXITCODE -ne 0) { throw '步骤校验失败' }
$version
```

打开[示例](../examples/input.steps.tsv)审核每个断言。示例需要项目 `Editor/production.tsv` 中已有 `menu` 任务。将下列清单的 `REVIEWED_SHA256` 替换成经审核的 64 位值，使用制表符，在 `Editor/acceptance.tsv` 中登记。`-` 表示只核对断言和证据，固定参考帧可替换成已独立确认的十进制摘要。

```text
BEACCEPT1	REVIEWED_SHA256
case	ui	menu	edit	-
case	ui	menu	ime	-
case	ui	menu	layout	-
```

每份步骤文件对应一个 PM 组，按 `case<TAB>task<TAB>caseId` 分块。任务和用例名区分大小写，限定 1 至 64 位英文字母、数字、点、下划线或连字符，首字符为英文字母或数字。组内须逐项匹配，执行顺序取自 PM 清单。整个分组文件为无 BOM UTF-8，最多 65536 字节、16 例，可用 LF 或 CRLF，允许一个末尾换行。行尾、顺序和空格都计入审核版本。同一 PM 清单共用一个版本，其他组如使用不同步骤文件应单独安排对应版本的验收。

每例的步骤按 LF 连接，不含 `case` 行和末尾换行，最多 32768 字节、128 条。必须包含 1 至 12 个 `capture`，最后一条必须是 `expect`。只接受 [Studio 输入解析器](../../scripts/input-plan.ps1) 允许的动作。搜索框按 Unicode 标量计数，最多 48 个。文本参数不得包含制表符、换行或控制字符。

| 指令 | 用途 |
| --- | --- |
| `click` | 点击 search、clear、select:编号 或允许的 command:编号，详见[原生工作台](../../docs/native-input.md) |
| `press`、`move`、`release` | 按住分隔条后移动并释放。也可在预览后按 Escape 或失焦取消 |
| `tap` 加 x、y，或 `drag` 加起点和终点的 x、y | 在 1920×1080 客户区模拟输入，起点受控件命中限制 |
| `type`、`preedit`、`commit` 加文本 | 输入字符、更新预编辑、提交输入法结果 |
| `cancel`、`blur` | 取消预编辑、失焦 |
| `key` 加 `shift+Left`、`ctrl+z` 等 | 使用列入白名单的导航、编辑和预设按键 |
| `capture` | 保存本步 PNG 和命中区域 |
| `expect` 加属性、预期值 | 核对 `query`、`empty`、`preedit`、`anchor`、`caret`、`focus`、`composition`、`preset`、`sidebar`、`inspector`、`bottom`、`gesture`、`mode`、`selected` 或 `tab` |

## 执行与判定

```powershell
$project = 'D:/Game'
$output = Join-Path ./build ('input-plan-' + [guid]::NewGuid().ToString('N'))
pwsh -NoProfile -File ./pm/input.ps1 -Project $project -Group ui -Steps $steps -Output $output
if ($LASTEXITCODE -ne 0) { throw "检查运行错误及 $output 下的证据" }
```

输出须使用工程以外、父目录已存在的本地新目录。输入和输出路径不得经过链接。每例遇到失败即停止该例，随后继续其他用例。完整组执行后，脚本用 `--results` 交由 `build/pm/blackengine-PM.exe` 复判。只有本组 `ready=true` 且结束时快照仍一致才成功。其他组缺测时，整份清单的 `allReady` 仍可为假。

打开输出目录的 `index.html` 可复核本组。页面按清单顺序排列用例，分别显示本组和整份清单的状态。单击最后一帧或“逐步回放”进入原生事件和命中区域。失败用例标出出错步骤及实测内容，参考帧不符时同时给出两份摘要。执行器未取得证据时只提供用例记录。页面无脚本，复用原始 PNG。同盘链接按相对路径解析，复制时请保留与 `build/input` 的相对位置，跨盘链接仅在原机有效。

- `acceptance.json` 和标准输出提供紧凑判定。`results.tsv` 保留测试前的版本、看板摘要和验收清单摘要。运行结束再次核对这三份文件与提交给 PM 的结果，发现改动则阻止放行。运行期间没有持续锁定项目，最终发布前仍应检查当前快照。
- `case-N.json` 是 PM 的短证据引用，包含用例键、分组版本、规范化单例 `planSha256`、主程序 `runnerSha256` 和判定。实际报告路径见 `report` 和 `html`，位于 `build/input` 的内容寻址子目录。报告保留步骤和输入原文，避免在测试中录入敏感信息。保管证据时同时保留该目录和本次输出。
- 逐帧按报告中的 `frames` 顺序对 PNG 原始字节计算 SHA-256，将每个 64 字符的小写十六进制串直接拼接，不加分隔符。对拼接串的 ASCII 字节再做 SHA-256，得到 `framesSha256`。取其前 15 个十六进制字符转为非负十进制字符串 `frame_hash`。`imageSha256` 保留每帧的完整摘要，`reportSha256` 校验原始 JSON 报告。短摘要用于回归比对，不能替代完整性认证。
- 断言失败时检查 `failedStep`、`reason`、`observed` 和失败步图片。执行器失败、未得到完整帧或证据校验失败时记录 `runner_error` 和 `frame_hash=-`，该例不能通过。运行环境和字体变化可能影响 PNG，固定参考值需要独立评审。

## 回归命令

```powershell
pwsh -NoProfile -File ./pm/tests/input.ps1
pwsh -NoProfile -File ./pm/tests/input.ps1 -Mismatch
pwsh -NoProfile -File ./pm/tests/input.ps1 -FrameMismatch
```

回归只在临时看板运行，分别检查正常通过、首例断言失败后输入法与工作区用例仍执行、参考帧不一致。后两条命令只有在准确捕获预期失败时才判定回归成功。
