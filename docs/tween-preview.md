# 补间单步预览

在引擎根目录使用 PowerShell 7.7+。Windows x64 工具从当前 Wang Release 构建临时原生程序，使用独立 GDI 窗口。它不载入游戏场景、不执行项目代码，也不替换已安装的 Editor。纯时间线模型位于 `src/editor/TweenPreview.wang`，使用默认的独立 `Curve`，不创建池。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 tween open ease=out_quad loops=2 yoyo=1
pwsh -NoProfile -File ./tools/be.ps1 tween sample from=-10 to=50 duration=0 delay=250 ticks=14 ticks=1 seek=14
pwsh -NoProfile -File ./tools/be.ps1 tween shot ./tween.png lang=zh-CN ease=out_quad loops=2 yoyo=1 ticks=72
pwsh -NoProfile -File ./tools/be.ps1 tween smoke
pwsh -NoProfile -File ./tools/be.ps1 test tests/TweenPreview.test.wang
pwsh -NoProfile -File ./tools/be.ps1 test Win32Ownership WindowText WindowWin32 WindowWheelFrame Gdi TextFieldView
```

## 如何操作

- `open` 默认暂停。点击按钮或按 Space 切换播放，左右方向键前后移动一帧，Home 回到起点并暂停，Esc 退出。拖底部时间条定位到最接近的帧，松手恢复拖动前的播放状态。到达末帧后暂停。再次播放从零开始。
- `sample` 不开窗口。每条命令输出一行 JSON，没有命令时输出初始状态。示例中前 14 帧仍为 -10，第 15 帧到达 50，定位回第 14 帧恢复 -10。
- `shot` 将末次状态绘制为 1920×1080 PNG，目标目录须已存在，文件不得已存在。图形采用独立曲线做 513 点采样，不会推进被测曲线。窗口数值保留三位小数，精确回归请读取 JSON。
- `smoke` 先对 ImeWin32、WindowWin32、Gdi 和 TweenPreviewCli 分别执行 `wang check --ownership`，任一失败即停止。单查入口会漏掉窗口缩放、编辑行测量等未调用的方法。随后创建隐藏窗口、绘制并呈现，调用交互窗口使用的键盘和鼠标路由测试播放、暂停、单步、拖动及重置。它不模拟物理输入设备。

## 参数和结果

配置置于播放命令之前，数值配置使用十进制整数。默认从 0 到 100，用 `out_cubic` 播放一次，60 Hz，时长 1000 毫秒。

| 配置 | 范围 |
| --- | --- |
| from、to | −1000000 至 1000000 |
| duration、delay | 每次时长及初始延迟，分别为 0 至 600000 毫秒 |
| loops、yoyo | 总播放次数 1 至 1000 或 -1（无限），yoyo 为 0 或 1。次数显式生效，观察完整往返时设 loops=2 |
| ease | [缓动表](tween.md) 中的正式名称 |
| hz | 每秒 1 至 1000 步 |
| lang | 跟随系统，可选 zh-CN、zh-TW、en |

命令按顺序执行，最多 256 条。`ticks=N` 调用 N 次固定步长的 Tick，N 为 0 至 100000，遇末帧停止。`seek=N` 用包含延迟的绝对帧号，从 0 到 endTick。`reset` 回到开头。无限循环只预览两次播放，到达观察范围末尾时不修改核心的完成标志。

JSON 中 uid 用十进制字符串避免丢失精度。tick 和 endTick 是当前及终止帧号，seconds 是预览时钟秒数，elapsed 为当前单程秒数，delayLeft 为剩余延迟秒数，progress 是当前单程的归一化进度。value、playsDone、reverse、playing、done 可直接用于回归。使用误差容限比较浮点值。进程之间不按 uid 比较回放结果。

## 窗口资源回归

Windows 下在独立进程中预热一次，再创建和释放 200 次隐藏窗口、内存 DC、字体和位图，比对前后的 GDI 与 USER 句柄数。该检查不统计普通堆内存。

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
& $w build-bin benchmarks/Win32Resources.wang --backend native --no-plugins -o build/win32-resources
if ($LASTEXITCODE) { throw 'Win32 resource build failed' }
& ./build/win32-resources/blackengine.exe
if ($LASTEXITCODE) { throw 'Win32 resource check failed' }
```
