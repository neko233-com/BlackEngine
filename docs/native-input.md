# Win32 输入回放与视觉验收

在 Windows x64 和 PowerShell 7.7+ 下，按[示例步骤](../examples/input/search.steps.tsv)启动一个隐藏的原生 Studio 窗口。窗口的客户区为 1920×1080，使用与交互式 `sandbox` 相同的控件、事件分发和绘制。运行时不读取当前用户的布局、工程代码或剪贴板，不向桌面其他窗口发送事件。

## 人工查看和 Agent 管道

```powershell
$plan = './examples/input/search.steps.tsv'
pwsh -NoProfile -File ./tools/be.ps1 preview input $plan
$r = pwsh -NoProfile -File ./tools/be.ps1 cui input $plan | ConvertFrom-Json
$r | Select-Object ok, checks, failedStep, reason, observed, report
pwsh -NoProfile -File ./tools/be.ps1 cui verify-input $plan $r.report
```

`preview` 打印离线 HTML 和 JSON 路径。`cui` 只返回摘要，失败时先读 failedStep、reason 和 observed，再按需打开证据。断言失败会在当前步骤自动截图并停止这一例。执行结果非零时保留失败证据。分组验证见 [PM 原生输入验收](../pm/docs/input.md)。

报告按内容保存在 build/input 下。一起保留 index.html、report.json 和 step-N.png，可整体复制到其他目录。页面左、右键切换截图，上、下键逐步检查，H 显示命中区域，1 切换原始像素。截图仅对应有图的步骤，未截图步骤可查看事件与输入状态。离线页检查图像解码与尺寸，重新计算摘要使用 verify-input。

`verify-input` 对照原始 TSV 的 SHA-256、实际指令、断言和顺序排列的 PNG 文件摘要。退出码 0 表示复核通过且用例通过，1 表示复核通过且用例失败，2 表示证据缺失或不一致。摘要用于发现文件变化。需要独立信任依据时，保留经过审核的 PM 参考摘要。计划含输入的原文，请使用测试数据。

## 步骤格式

UTF-8 无 BOM，列间为制表符，换行用 LF 或 CRLF。最多 32768 字节、128 步，至少一个 expect 和 1 到 12 个 capture。坐标从客户区左上角开始，X 为 0 到 1919，Y 为 0 到 1079。

| 指令 | 参数 | 行为 |
| --- | --- | --- |
| click | search、clear、select:对象编号、command:命令编号 | 在当前命中表中找到首个匹配项，确认中心点未被其他控件遮挡 |
| tap | X、Y | 只允许落在 click 支持的控件上 |
| press | split:13、split:7 或 split:10 | 按住侧栏、检查器或底栏分隔条 |
| move、release | X、Y | 在客户区绝对坐标移动或松开分隔条 |
| drag | X、Y、终点 X、终点 Y | 从搜索框开始选择一段文字 |
| type | 单行文字 | 发送 UTF-16 单元到本窗口的 WM_CHAR 队列 |
| preedit | 预编辑文字 | 显示带下划线的替换预览，保持原查询 |
| commit | 最终文字 | 一次替换所选文字，产生一条撤销记录 |
| cancel、blur | 无 | 取消预编辑或模拟离开输入框 |
| key | 按键名 | 导航、编辑或切换模板 |
| expect | 字段、期望值 | 精确比较 |
| capture | 无 | 保存窗口绘制缓冲和命中表 |

- 可用按键为 Left、Right、Home、End 及对应的 shift+ 组合，另有 Backspace、Delete、Tab、Enter、Escape、F1、F2、ctrl+f、ctrl+a、ctrl+z 和 ctrl+y。先结束搜索再按 F1 或 F2 切换模板。
- 可比较 query、preedit、caret、anchor、focus、composition、preset、empty。focus 为 search 或 none，composition 为 active 或 none，preset 为 studio 或 admin，empty 为 true 或 false。
- 位置使用从 0 开始的 Unicode 标量下标。表情的高低代理对占一个位置，多个标量组合显示的字形可能占多个位置。Studio 搜索上限 48，Project 资源搜索上限 64。回放中单次输入超出剩余容量时整步拒绝。
- 通过 PostMessageW 投递本窗口的点击、拖选、普通按键、字符及失焦消息。Ctrl 组合键在分发器内构造，预编辑和提交复用 WM_IME_COMPOSITION 解码后的事件顺序。回放不改变系统键盘状态，不需要指定输入法。
- 交互式 Win32 窗口读取消息队列里的合成串和结果串，只有焦点窗口可设置候选位置。Wang 目前以 DefWindowProcW 为窗口过程，直接同步发送的输入法消息可能绕过队列。真实候选窗、不同输入法和跨屏 DPI 仍需分别实测。

## 工作区操作

[工作区样例](../examples/input/workspace.steps.tsv)使用同一原生窗口，覆盖拖拽预览、失焦取消、打开扩展、切换运行模式和两套模板。支持 command:7 切换运行模式，14 和 15 选择编辑器和后台，16、17、20、21、24 打开 Project、Console、Extensions、Lighting、Material。只执行当前可见且可用的控件，文件、删除和其他命令不会被投递。

```powershell
$script = './examples/input/workspace.steps.tsv'
$drag = pwsh -NoProfile -File ./tools/be.ps1 cui input $script | ConvertFrom-Json
pwsh -NoProfile -File ./tools/be.ps1 cui verify-input $script $drag.report
```

- 每次 press 必须以 release、key Escape 或 blur 结束。拖动期间可以 capture、expect 或尝试 F1、F2，工作区在拖动结束前保持原预设。后台无底栏，尝试按住底栏会在该步失败。
- 位置按抓取点的位移计算，保留按下时鼠标与分隔条边缘的偏移。交互窗口可双击单条分隔条恢复默认，回放不会按执行速度推断双击。
- 新增可断言的 sidebar、inspector、bottom 记录请求的像素尺寸。gesture 取 split 或 none，tab 是当前标签名，mode 为 edit 或 play，selected 是实体编号。后台的 bottom 为 0。
- 报告按 P 开关最近指针轨迹。pointerX、pointerY 是操作的客户区坐标，单步拖选记录终点，非指针步骤为 -1。target 保留语义目标。verify-input 复核坐标、相应原生消息数量、按下和释放状态。早期纯文本报告仍可复核。
- 要验证实际项目编辑器中的标签换位、嵌套停靠、复位与历史，请使用[项目布局回放](../editor/docs/layout-replay.md)。两个工具的场景和证据分开保存。

## 验证边界

```powershell
pwsh -NoProfile -File ./tools/test-studio-input.ps1 -Interpreter
pwsh -NoProfile -File ./tools/test-input-evidence.ps1 -Report $r.report
pwsh -NoProfile -File ./tools/be.ps1 sandbox smoke
```

[Project 资源搜索](../editor/docs/browser.md)也使用 text_field 编辑模型。项目编辑器的受管回放通过录制宿主检查 2D 和 3D 工程。原生 Studio 截图覆盖独立的 Win32 工作台。完整项目窗口仍需要私有 Wang GUI，游戏玩家的输入验证另见[画布验收](canvas-testing.md)。
