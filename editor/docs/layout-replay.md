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

## 步骤格式

使用 UTF-8 无 BOM，参数间为制表符，LF 或 CRLF 均可。每个计划最多 8192 字节、64 步，至少一次 expect，1 到 6 次 capture。仅允许内置模板和下面的操作。每个工程独占临时用户目录和项目副本，不接收任意工程路径、脚本或文件操作。

| 指令 | 参数 | 验收含义 |
| --- | --- | --- |
| resize、cancel-resize | 分隔条、带方向的位移 | 在当前命中框中央按下，横向拖动竖线或纵向拖动横线，再释放或按 Escape |
| reset | 分隔条 | 双击该分隔条，恢复自动布局或平分自定义分区 |
| dock、cancel-dock | 来源标签、目标面板、位置 | 从标签发起拖拽，在目标面板内松开或按 Escape |
| undo、redo | 无 | 用布局历史快捷键撤销或重做 |
| expect | styles、布尔值 | 检查工作区和后台的主题是否都加载成功，见[样式验收](responsive-theme.md#验证) |
| expect | custom、布尔值 | 检查是否启用了自定义树 |
| expect | auto、轴名、布尔值 | 检查预设布局是否保留该轴的自动尺寸请求 |
| expect | above 或 leftOf、面板 A、面板 B、布尔值 | 比较 A 的底边与 B 的顶边，或 A 的右边与 B 的左边 |
| expect | undo 或 redo、0 到 32 | 比较当前布局历史条数 |
| capture | 可选 overview、diagnostics、panels | 记录 PNG、绘图指令和命中区域。总览和诊断录制后关闭，panels 保持在 F9 面板 |

分隔条为 ResizeLeft、ResizeRight、ResizeMiddle、ResizeDock 或 ResizeExtra1 至 ResizeExtra4。位移为 -999 至 999 的非零整数，向右和向下为正。来源标签可以是 Scene、Game、HierarchyTab、InspectorTab、Project、Console、Performance、Agent 或 Panels，须在当前界面中可见。目标面板为 Scene、Game、Hierarchy、Inspector 或 Dock。位置为 Left、Right、Top、Bottom 或 Center，实际可停靠范围受布局和最小尺寸限制。自动轴名为 left、right、middle 或 dock，布尔值为 true 或 false。

提交类指令必须改变布局，取消类指令必须维持原布局。不可用目标、超出窗口、不可撤销、未保存变更或断言不符合预期时，该例保存失败帧并停止，其余工程继续。指令本身无效会在运行前拒绝。整组通过返回 0，验收失败返回 1，解析或运行错误返回 2。

## Agent 复核

默认只需查看摘要中的 ok 和 runs。失败时读取 failedStep、reason 和 observed，再定位第 N 步的 step-N.png。详细记录采用 blackengine.layout-replay/1，trace 按输入顺序保留指令、每个可见面板的像素矩形和布局历史计数，frames 是关键帧名到 PNG 文件 SHA-256 的映射。planSha256 对应原始步骤文件字节，包括行尾。报告中 backend 为 recording。

```powershell
$summary = Join-Path (Split-Path $r.html) 'summary.json'
pwsh -NoProfile -File ./tools/test-layout-input.ps1 -Summary $summary
pwsh -NoProfile -File ./tools/test-layout-input.ps1 -Negative
```

第一条脚本只复核上面给出的示例计划，独立检查坐标、指令顺序和 PNG 摘要。第二条故意在拖动后要求中间列保持自动尺寸，检查两个工程均在第 2 步报告实际值 false 并保存失败帧。
