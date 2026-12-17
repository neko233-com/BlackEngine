# 项目数据面板

将清单保存在项目根目录下的 `Editor/panels.beui`。面板按声明顺序组织只读指标、提示和编辑器快捷入口。数据来自当前编辑器会话，清单只声明要显示的字段和按钮目标。

## 两个互相跳转的面板

下例的列之间是一个实际的制表符 Tab。保存为无 BOM 的 UTF-8 文本，保留第一行的版本标识。

```text
BEPANEL1
panel	status	Project status	项目状态
section	overview	Overview	概览
metric	current_template	Template	模板	template
metric	current_layout	Layout	布局	layout
metric	current_selection	Selected	当前选择	selected
divider	status_break
label	tip	Review diagnostics before building	构建前请检查诊断信息
button	open_diagnostics	Review diagnostics	检查诊断	panel:health
panel	health	Diagnostics	诊断
metric	error_count	Errors	错误	errors
metric	warning_count	Warnings	警告	warnings
button	open_console	Open console	打开控制台	Console
button	return_status	Back to project status	返回项目状态	panel:status
```

## 行格式

| 行类型 | 依次填写的列 | 用途 |
| --- | --- | --- |
| `panel` | `panel`、ID、英文、中文 | 开始一个面板 |
| `section` | `section`、ID、英文、中文 | 分节标题 |
| `label` | `label`、ID、英文、中文 | 固定说明文字 |
| `metric` | `metric`、ID、英文、中文、绑定名 | 显示只读值 |
| `button` | `button`、ID、英文、中文、操作名 | 跳转到编辑器入口或已声明面板 |
| `divider` | `divider`、ID | 分隔线 |

每个子项属于最近声明的面板。首个子项之前必须有面板。不能用空格代替制表符，不支持空行、注释、额外列或正文转义语法。可用 LF 或 CRLF 换行，文件末尾可有一个换行。

所有面板和子项共享一个 ID 命名空间。ID 以小写英文字母开头，后续只允许小写字母、数字和下划线，总长 1 至 32。英文和中文各 1 至 64 个字符，均不可省略或带有首尾空白。正文禁止控制字符、双向文本控制符、Unicode 行分隔符和 BOM。

整个文件最多 65536 个 UTF-8 字节，最多 257 行，含版本行。每份清单最多 16 个面板，每个面板必须有 1 至 64 个子项，分隔线也计入数量。

## 绑定与操作

绑定名和操作名区分大小写。每个 `metric` 的最后一列只能取下列绑定名之一。

| 类别 | 绑定名 |
| --- | --- |
| 项目与选择 | `selected`、`template`、`sceneDirty`、`gameDirty` |
| 视图与布局 | `viewport`、`layout`、`zoom`、`projection` |
| 诊断与采样 | `errors`、`warnings`、`samples`、`lastTick` |
| 工具 | `tools` |
| 音频块与来源 | `audioBlock`、`audioActive`、`audioTalkers`、`audioSending` |
| 音频状态 | `audioQueued`、`audioLost`、`audioClipped`、`audioCaptureErrors`、`audioOutputErrors` |
| 左右声道 PCM 峰值 | `audioMaster`、`audioBgm`、`audioSfx`、`audioVoice`、`audioNarration` |

音频绑定只读 F8 已验证的当前采样块，缺测显示 `—`。点击[面板设计器](panel-designer.md)的 **+ 音频页** 可一次插入全部音频绑定。

按钮支持 `Scene`、`Game`、`Inspector`、`Hierarchy`、`Project`、`Console`、`Agent`、`Performance`、`Focus`、`TreeSearch`、`Find`、`Diagnostics`、`ProjectSettings`、`BuildSettings`、`Devices`、`Sprites`、`AudioMonitor`。

使用 `panel:health` 跳转到本文件内 ID 为 `health` 的面板。允许引用后面才声明的面板。目标必须是面板，不能是子项。跳转只在点击时触发。操作列禁止脚本、文件路径、命令行、`Run` 和其他未列出的动作。

## 接入与排错

`editor/src/panel_manifest.wang` 只解析文本。宿主负责文件访问、切换语言、取得只读数据和分派允许的动作。

- `manifest.parse(text)` 返回 `Book`。成功时 `ok` 为真，`panels` 保存所有面板，面板的 `items` 保持文件中的顺序。
- `manifest.index(book,id)` 返回从 0 开始的面板索引，未找到返回 `-1`。
- `Item.value` 保存指标绑定或按钮操作。其余类型的值为空字符串。分隔线的 `en` 和 `zh` 也为空字符串。
- 任一行失败时整份清单作废。`ok` 为假，`panels` 为空，`error` 给出原因。`line` 从 1 开始，空面板定位到其声明行，错误跳转定位到按钮行。文件整体超出字节限制时 `line` 为 0。

在仓库根目录通过受管进程运行解析器测试。

```powershell
. ./scripts/guard.ps1
$wang = Get-Wang
Push-Location editor
try {
    Invoke-BeProcess $wang @('test','tests/panel_manifest.test.wang','-j','1') 90
    Invoke-BeProcess $wang @('test','tests/panel_manifest.test.wang','-j','1','--native') 90
} finally {
    Pop-Location
}
```
