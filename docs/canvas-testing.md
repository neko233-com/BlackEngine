# 画布自动化和验收

在仓库根目录使用 PowerShell 7.7+。回放程序对临时工程操作，PM 读取指定项目的策划清单。两者不执行用户工程脚本。默认不安装编辑器，不启动服务。

## 从项目管理到证据

```powershell
pwsh -NoProfile -File ./pm/build.ps1
pwsh -NoProfile -File ./pm/tests/canvas.ps1
pwsh -NoProfile -File ./pm/tests/canvas.ps1 -Mismatch
pwsh -NoProfile -File ./pm/tests/canvas.ps1 -InvalidSteps
pwsh -NoProfile -File ./pm/tests/canvas.ps1 -CanvasGpu
pwsh -NoProfile -File ./pm/tests/canvas.ps1 -Bindings
pwsh -NoProfile -File ./pm/tests/canvas.ps1 -Signal -CanvasGpu
```

基础回放使用 [Station](../examples/preview/Station.canvas) 和[两条示例用例](../pm/examples/station.steps.tsv)，在临时工程追加排序用例。`-Mismatch` 故意改错选择用例的参考摘要，检查另外两项仍然通过。`-InvalidSteps` 检查点击画布外、无焦点输入、同级序号错误、纹理坐标越界、颜色不符和在 V1 跳帧能否分别留下失败证据。`-CanvasGpu` 强制使用本机硬件绘制画布，缺少支持时终止验收。

自己的项目需要有 [PM 账本和分组清单](../pm/docs/acceptance.md)。准备画布和步骤文件，示例如下。用制表符分列，每个 case 依次填写任务 ID 和用例 ID。每个用例从同一份初始画布开始。

```text
case	menu	select
tap	940	548
expect	selected	10
case	menu	edit
click	row:10
click	field:label
type	OPEN CHANNEL
expect	label	OPEN CHANNEL
drag	940	548	952	554
expect	x	4
```

- `click` 使用控件 ID，支持 row:编号、field:属性、undo、redo、snap、fit、pan、duplicate、child、panel、button、text、earlier、later。首次排序弹出提示，紧接着用 `click` 配 `yes` 确认或 `no` 取消。确认操作仅适用于排序提示。
- `tap` 和 `drag` 使用 1920×1080 客户区内的画布坐标。拖动还需终点。输入必须命中设计器画布。未命中时当前用例失败。
- `type` 向已聚焦字段输入 1 到 96 个可打印 ASCII 字符，随后按 Enter。当前画布格式的文字范围同样适用。
- 最后一步必须是 `expect`。比较字段支持 selected、layers、kind、x、y、w、h、color、label、radius、background、undo、parent 和 sibling。parent 是父节点行号，根节点为 −1。sibling 是从 0 开始的同级序号。两者都要求选中有效元素。每个步骤文件只对应一个组，最多 16 例、每例 64 步，文件上限 32768 字节。

### 检查粒子与指定帧颜色

`-Bindings` 验收 V2 的新增、重排、撤销和混合批次。`-Signal` 运行[发射按钮用例](../pm/examples/signal.steps.tsv)，检验跳到第 17 帧、回到起点、再次定位后的颜色与最终纹理摘要。两者可以分别加 `-CanvasGpu`。默认使用软件画布。两种后端共用录制窗口，硬件模式仅替换画布纹理的渲染。

- `click` 加 `uid:7001` 在 V2 层级中查找稳定 UID，必要时滚动到目标再点击。可断言 uid 和 parentUid，根层的 parentUid 为 0。
- V2 支持点击 particles、blend、prev、next 和 rewind。count、size、alpha、dx、dy、period、seed 可用 field:字段名编辑，并配合 expect 验证。blend 取 add 或 alpha。particles 表示提交的粒子数，batches 表示批次数。
- `seek` 的参数是 0 到 2147483647 的绝对动画刻度，定位后停止自动播放。用 `expect` 配 `tick` 验证。计划禁止启动连续播放。
- `expect`、`rgb:192,108`、`60F1C8` 以制表符分列。坐标以原始画布纹理左上角为原点，取圆角遮罩前的 RGB，必须使用六位大写十六进制。采样与缩放、窗口字体无关。case-N.json 的 state.samples 记录 tick、x、y 和 rgb。越界返回 outside_texture，颜色不符时 state.observed 保留实测值。

### 在自有项目中运行

把下列四个路径换成实际路径。输入版本为两个文件 SHA-256 小写十六进制串按顺序拼接后，再按 ASCII 取一次 SHA-256。换行也参与版本计算。将得到的摘要填入清单首行的版本列。项目的任务内容和清单另有独立版本校验。建议在清单中人工审定参考帧摘要，避免用本轮实测结果自动更新基线。

```powershell
$project = 'D:/Games/Relay'
$asset = "$project/assets/Station.canvas"
$steps = "$project/Editor/station.steps.tsv"
$out = "build/qa-$([guid]::NewGuid().ToString('N'))"
. ./editor/tools/canvas-plan.ps1
$assetHash = Get-CanvasDigest (Get-CanvasPlanBytes $asset 32768)
$stepHash = Get-CanvasDigest (Get-CanvasPlanBytes $steps 32768)
Get-CanvasDigest ([Text.Encoding]::ASCII.GetBytes($assetHash+$stepHash))
```

```powershell
pwsh -NoProfile -File ./editor/tools/test-editor-contract.ps1 -PlanProject $project -PlanGroup ui -CanvasAsset $asset -CanvasSteps $steps -TraceDir $out
Get-Content -LiteralPath "$out/acceptance.json"
```

Agent 先读 `acceptance.json`。组内全部通过时 ready 为真。各组全部通过才有 allReady。case-N.json 记录步骤、事件坐标、失败步骤序号、状态、截图名和 SHA-256。按需读取同名 PNG 或 hits.tsv。results.tsv 引用旁边的 JSON，可再次交给 PM 复核。输入摘要绑定画布及步骤，未包含本地编译器或可执行文件版本。

发生操作或断言失败时，先查 case-N.json 的 instruction、state.failedStep、state.reason 和 state.observed。步骤号从 1 开始。坐标未命中、控件不可用、没有文本焦点、拖动目标无效和断言不符各自记录。该例停止，其余用例继续。PM 仍会拒绝整个组。输入不符合步骤语法、版本不匹配或硬件初始化失败会中止运行。

实际计划也可在 test-editor-contract.ps1 命令中追加 `-CanvasGpu`。编辑器自身两种模板的设备复用、尺寸变更、同级拖动、撤销、冲突和热重载可用下列命令验证。

```powershell
$trace = "build/canvas-gpu-$([guid]::NewGuid().ToString('N'))"
pwsh -NoProfile -File ./editor/tools/test-editor-contract.ps1 -Replay -Matrix -CanvasGpu -TraceDir $trace
Get-Content "$trace/*.canvas.jsonl"
pwsh -NoProfile -File ./editor/tools/render-ui-frame.ps1 -Trace "$trace/gpudesign.tsv" -Output "$trace/gpudesign.png" -ContractFonts
```

回放调用实际工作区的 poll、event 和 draw，使用独立的内存记录后端。PNG 使用系统字体渲染绘制指令。textureHash 是运行时画布 RGB 的十进制摘要，不包含圆角遮罩或编辑器外框。截图的 SHA-256 用于检查证据文件，无法替代对原生窗口的验证。

## Windows 原生输入

以下命令使用两个受管进程名额，需在全量测试结束后串行运行。临时 Demo2D 玩家接收自己的隐藏窗口消息，验证拖动、松手、焦点切换、重置、按键掩码、时间步和渲染读回。输出路径由脚本打印。

```powershell
. ./scripts/guard.ps1
foreach ($backend in 'wgl','d3d12') {
    Invoke-BeProcess (Get-Command pwsh).Source @('-NoProfile','-File','./tools/windows/test-pointer-input.ps1','-GraphicsBackend',$backend) 600
}
```

仅在 Demo2D 的隐藏 `--verify` 进程中发送 M、阶段字节、横坐标和纵坐标。阶段 0、1、2 对应移动、按下、松开，坐标采用无符号小端 16 位。先发送聚焦事件 A。用 Read-Frame 的 `-Pointer Move|Down|Up -X N -Y N` 构造包，随后用 `-ElapsedNs` 推进模拟。证据包含窗口动作、模拟状态和像素摘要。玩家此接口没有自由文本或输入法支持。

## 代码热重载

Windows 玩家构建和热重载 DLL 通过 `Get-Wang -CppEmitter` 选择带 `--emit-cpp` 原生后端的编译器（默认 `wang build`）。未明确指定 WANG_EXE 时使用本机经散列核对的 build/toolchain/wang.exe。常规引擎测试继续用 workflows 版本。Windows 测试还依赖图标构建工具，若未安装，先执行 `npm ci --prefix tools/icons --ignore-scripts --no-audit --no-fund`。

工程脚本热重载使用独立的 Windows 游戏逻辑 DLL 管道，必须看到玩家接受新一代代码并保持同一进程。以下测试在临时官方模板上核对代码、资源更新、旧包拒绝、帧状态、模块释放与恢复。3D 额外检查粒子时钟和颜色。查看证据目录中 renderer.txt 的 CODE accepted 和 CODE rejected，以及 frames.json 中的进程号与状态。测试退出后仅保留证据及目录归属标记。

```powershell
$ErrorActionPreference='Stop'
. ./scripts/guard.ps1
foreach ($demo in 'demo2d','demo3d') {
    $run=New-BeRunCache
    try {
        $copy=Join-Path $run.FullName 'Game'
        pwsh -NoProfile -File ./tools/templates.ps1 -Action Create -Id $demo -ScenePreset gameplay -Project $copy
        if ($LASTEXITCODE) { throw 'Template creation failed' }
        $options=@('-NoProfile','-File','./tools/windows/test-game-reload.ps1','-Project',$copy)
        if ($demo -eq 'demo3d') { $options+='-Particles' }
        Invoke-BeProcess (Get-Command pwsh).Source $options 840
    } finally { Close-BeRunCache $run }
}
```

画布文件自动重载、重新编译成功和玩家接受代码应分别记录。
