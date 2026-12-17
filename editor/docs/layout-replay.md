# 项目编辑器的停靠布局验收

在仓库根目录用 PowerShell 7.7+ 运行[示例](../../examples/input/docking.steps.tsv)。Windows 上默认回放两个隔离工程，分别使用 3D 场景和 2D 图集。加上 matrix 可一次覆盖 1920×1080、2560×1440、3840×2088 三个客户区尺寸。

```powershell
$steps = './examples/input/docking.steps.tsv'
pwsh -NoProfile -File ./tools/be.ps1 preview docking $steps
$r = pwsh -NoProfile -File ./tools/be.ps1 cui docking $steps matrix | ConvertFrom-Json
$r.runs | Select-Object template,width,height,checks,failedStep,reason,observed
```

每次在 build 下生成独立的 docking 目录。index.html 可离线打开，按左右键切换关键帧，切换分辨率和模板可对照同一步。单击面板名称标出边界，再点一次取消。查看原图和 JSON 时保留同级子目录。归档后可按分辨率及模板名在对应子目录打开 report.json，summary.json 中的绝对路径指向原开发机。

回放使用完整编辑器的布局模型、坐标命中、输入分发、场景投影、面板绘制指令和布局保存逻辑。录制宿主生成鼠标和键盘事件，按指令绘制原尺寸 PNG，文字使用系统字体。它不能验证系统鼠标捕获、私有 GUI 的真实字体和 GPU 合成、浮窗跨屏或玩家原生子窗口。另有[Win32 工作台原生输入](../../docs/native-input.md)用于检查窗口消息、文本编辑和指针捕获状态。

## 吸附回放

在仓库根目录运行下列命令。这个[示例](../../examples/input/docking-snap.steps.tsv)按 1920×1080 的实际位移设计。其他分辨率需按相邻分区尺寸调整位移。

```powershell
$r = pwsh -NoProfile -File ./tools/be.ps1 cui docking examples/input/docking-snap.steps.tsv | ConvertFrom-Json
pwsh -NoProfile -File ./tools/test-layout-input.ps1 -Summary (Join-Path (Split-Path $r.html) summary.json)
```

第 2 步和第 20 步截图分别显示左右和上下吸附。查看 `previewShare` 和 `panels` 可复核拖动中的比例与边界。BEL 始终表示当时已提交的布局。要复用松手后的几何，下载第 11 或第 24 步的 BEL。复核脚本会独立比较预览与提交时的每个面板矩形、比例和历史记录。

## 步骤格式

使用 UTF-8 无 BOM，参数间为制表符，LF 或 CRLF 均可。每个计划最多 8192 字节、64 步，至少一次 expect，1 到 6 次 capture。仅允许内置模板和下面的操作。每个工程独占临时用户目录和项目副本，不接收任意工程路径、脚本或文件操作。

| 指令 | 参数 | 验收含义 |
| --- | --- | --- |
| resize、cancel-resize | 分隔条、带方向的位移 | 在当前命中框中央按下，横向拖动竖线或纵向拖动横线，再释放或按 Escape |
| snap-resize、cancel-snap-resize | 分隔条、带方向的位移 | 按住 Shift 调整分隔条，释放或取消 |
| capture | snap、分隔条、带方向的位移 | 记录 Shift 拖动中间帧并按 Esc，核对布局存储、撤销和重做未变 |
| expect | share、分隔条、0 至 100 的整数 | 检查左侧或上侧在可用空间中的实际百分比，四舍五入到整数 |
| reset | 分隔条 | 双击该分隔条，恢复自动布局或平分自定义分区 |
| dock、cancel-dock | 来源标签、目标面板或 Workspace、位置 | 从标签发起拖拽，在目标面板内或整个工作区外沿松开或按 Escape |
| dock-group、cancel-dock-group | 工具、目标面板或 Workspace、外沿 | 移动工具所在的整个标签组，或在松开前取消 |
| merge-group、cancel-merge-group | 工具、目标工具、Before 或 After | 将整个来源组插到目标标签之前或之后，或在松开前取消 |
| undo、redo | 无 | 用布局历史快捷键撤销或重做 |
| expect | styles、布尔值 | 检查工作区和后台的主题是否都加载成功，见[样式验收](responsive-theme.md#验证) |
| expect | custom、布尔值 | 检查是否启用了自定义树 |
| expect | auto、轴名、布尔值 | 检查预设布局是否保留该轴的自动尺寸请求 |
| expect | together、工具 A、工具 B、布尔值 | 检查两个工具当前是否在同一组 |
| expect | edge、面板或工具名、外沿、布尔值 | 比较目标是否占满工作区指定的一整条边 |
| expect | above 或 leftOf、面板 A、面板 B、布尔值 | 比较 A 的底边与 B 的顶边，或 A 的右边与 B 的左边 |
| expect | undo 或 redo、0 到 32 | 比较当前布局历史条数 |
| capture | 可选 overview、diagnostics、panels | 记录 PNG、绘图指令和命中区域。总览和诊断录制后关闭，panels 保持在 F9 面板 |

分隔条为 ResizeLeft、ResizeRight、ResizeMiddle、ResizeDock 或 ResizeExtra1 至 ResizeExtra4。位移为 -999 至 999 的非零整数，向右和向下为正。来源标签可以是 Scene、Game、HierarchyTab、InspectorTab、Project、Console、Performance、Agent 或 Panels，须在当前界面中可见。目标面板为 Scene、Game、Hierarchy、Inspector 或 Dock。位置为 Left、Right、Top、Bottom 或 Center，实际可停靠范围受布局和最小尺寸限制。自动轴名为 left、right、middle 或 dock，布尔值为 true 或 false。

## 工作区外沿

把目标写成 `Workspace`，位置可选 `Left`、`Right`、`Top`、`Bottom`。中心没有停靠目标。与停到某个面板的边缘不同，拖到工作区外沿会在整个布局旁边开辟一区。

`expect edge` 接受 Scene、Game、Hierarchy、Inspector、Project、Console、Performance、Agent 或 Panels。工具名按当前所属的标签组检查。拖动层级标签时使用 `HierarchyTab`，检查矩形时使用 `Hierarchy`。左右两边必须贯穿工具栏与状态栏之间的全部高度，上下两边必须横跨整个客户区。比如先把 Scene 停在左侧，再把 Console 停在底部，Scene 仍贴左，但不再占满整条左边。撤销第二次停靠后，Scene 再次占满左边。

[外沿示例](../../examples/input/docking-edges.steps.tsv)同时检查取消、撤销和重做。

```powershell
$edges = './examples/input/docking-edges.steps.tsv'
$r = pwsh -NoProfile -File ./tools/be.ps1 cui docking $edges matrix | ConvertFrom-Json
$r.runs | Select-Object template,width,height,checks,failedStep,reason,observed
```

## 工具组

`dock-group`、`merge-group` 及其取消操作的来源必须是工具名，限 Project、Console、Performance、Agent、Panels，大小写必须一致。`dock-group` 的目标可选 Workspace、Scene、Game、Hierarchy、Inspector 或 Dock，位置限 Left、Right、Top、Bottom。`merge-group` 的目标也是工具名。组名随布局变化，指令只需填写组内一个工具的名称。原有 `dock Project` 指令保留对普通面板使用 Shift 拖动整组的行为。目标为 Workspace 时，`dock Project` 只移动单个标签，`dock-group Project` 移动整个组。

[工具组示例](../../examples/input/docking-groups.steps.tsv)先把 Console 拆到底部，再把含 Project 的组移到右侧。取消一次合并后，把 Project 组插到 Console 前面，用 `expect together` 检查合并、撤销和重做后的成员归属。报告中 firstGroup 和 secondGroup 分别对应这一行的两个工具，值是同一步 panels 中的组名。

```powershell
$groups = './examples/input/docking-groups.steps.tsv'
$r = pwsh -NoProfile -File ./tools/be.ps1 cui docking $groups matrix | ConvertFrom-Json
$r.runs | Select-Object template,width,height,checks,failedStep,reason,observed
```

## 失败与恢复

提交类指令必须改变布局，取消类指令必须维持原布局。不可用目标、超出窗口、不可撤销、未保存变更或断言不符合预期时，该例保存失败帧并停止，其余工程继续。指令本身无效会在运行前拒绝。整组通过返回 0，验收失败返回 1，解析或运行错误返回 2。

## Agent 复核

默认只需查看摘要中的 ok 和 runs。失败时读取 failedStep、reason 和 observed，再定位第 N 步的 step-N.png。详细记录采用 blackengine.layout-replay/1，trace 按输入顺序保留指令、每个可见面板的像素矩形和布局历史计数，frames 是关键帧名到 PNG 文件 SHA-256 的映射。planSha256 对应原始步骤文件字节，包括行尾。外沿断言的 edgePane 记录实际参与比较的面板或工具组键，可用它在同一步的 panels 中读取矩形。报告中 backend 为 recording。

`toolTabs` 按组列出工具顺序，包含需要滚动才能看到的标签。`toolGroups` 给出组内活动项。报告的“面板尺寸”区按这个顺序显示标签，蓝底对应活动项。使用 `expect together` 时，`firstGroup` 和 `secondGroup` 分别是两个工具当时的组名，可以用 `toolTabs` 交叉核对。

```powershell
$summary = Join-Path (Split-Path $r.html) 'summary.json'
pwsh -NoProfile -File ./tools/test-layout-input.ps1 -PlanOnly
pwsh -NoProfile -File ./tools/test-layout-input.ps1 -Summary $summary
pwsh -NoProfile -File ./tools/test-layout-input.ps1 -Negative
```

`-PlanOnly` 在本地测试指令格式和四边几何条件。`-Summary` 根据文件摘要复核上述三个示例之一，独立检查坐标、指令顺序和 PNG 摘要。外沿和工具组示例还会逐个比较取消、撤销与重做前后所有面板的矩形。`-Negative` 故意在拖动后要求中间列保持自动尺寸，检查两个工程均在第 2 步报告实际值 false 并保存失败帧。

## 复用关键帧布局

离线报告会嵌入经过摘要校验的布局数据。右上角的“保存布局”下载当前关键帧的 `.bel`，切换帧、分辨率或模板会同时更新下载目标。每个关键帧在 report.json 中提供同目录相对文件名 `layoutFile` 和 `layoutSha256`。Agent 可以直接使用 runs 内最后一张关键帧的绝对路径，也可以从 report.json 选择某一步。

```powershell
$run = pwsh -NoProfile -File ./tools/be.ps1 cui docking ./examples/input/docking-groups.steps.tsv | ConvertFrom-Json
$file = Join-Path (Split-Path $run.runs[0].report) 'step-14.bel'
$r = pwsh -NoProfile -File ./tools/be.ps1 cui layout $file matrix | ConvertFrom-Json
$r.runs | Select-Object template,width,height,ok,reason,layoutSha256
$summary = Join-Path (Split-Path $r.html) 'summary.json'
pwsh -NoProfile -File ./tools/test-layout-input.ps1 -Summary $summary -LayoutFile $file
```

`preview layout` 给人阅读，`cui layout` 输出 JSON。两者一次读取 1 至 1024 字节，在隔离工程中用相同字节回放文件选择和确认，比较导入前后的布局。仅带显式文件参数的计划允许 `import-layout` 和 `expect imported true`。普通停靠 TSV 无法指定任意路径。无效内容报告 `invalid_layout`，尺寸不足报告 `layout_too_small`，失败时保留当前工作区的截图及布局。退出码 0 表示通过，1 表示回放失败，2 表示输入或运行错误。
