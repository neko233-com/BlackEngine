# 闪避接上挑的输入、命中反馈与三敌人帧预算

2026-12-22，macOS Apple M4，wang-gui v0.4.0，OpenGL 1280×720。使用本地同级 Wang release，压力对照前后 SHA-256 相同，为 `FB8343F68D1A7C92085274854B1AA102801A37C1D0320B291D6A7F54FFE73DDE`。与[上次近墙取证](Counter.md)的编译器不同。两次测量不作性能趋势比较。

## 操作与复验

在仓根执行，沿用 [README](README.md) 已核验的 GUI 缓存，保持前台窗口。

```powershell
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode counter-proof
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode replay
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode replay -Counter
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode stress -Rigged -Enemies 3 -Rounds 4 -Flash 0
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode stress -Counter -Enemies 3 -Rounds 4 -Flash 0
```

游玩用 `-Mode play -Counter`。按方向和空格闪避，闪避中按 J 可在落脚时接上挑。也可以同时按下方向、空格和 J，短按释放后方向仍随闪避请求保存。用 E 放置局部减速场。默认关闭全屏黑白闪，仍有命中提示。普通攻击与落脚后空过一个世界步才开始的攻击不走上挑。玩法未自动切换默认动作。

## 时钟和输入

[原生探针](tests/CounterProof.wang) 的两条路径从同一默认战斗状态开始，逐步比较全部状态哈希。对照路径由[固定输入](tests/CounterTape.wang)直接驱动 Combat。窗口路径用 Session.Feed 提供方向和空格组合，用本进程 AppKit 事件队列、gui.poll 和 Session.Poll 读取 J 与 E，再在同一模拟步前释放。使用 Session.Step 消费动作，每步更新姿态。首个绘制帧之前已处理两步，表中 tick 从 1 开始。

| 分支 | 输入进入模拟 | 闪避开始 | 上挑开始 | 命中 | 首次绘制命中的 tick | 命中时世界步 / 敌人步 | 检查至 tick | 终态哈希 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| 普通 | 11 | 11 | 27 | 33 | 34 | 33 / 32 | 60 | 761991250 |
| 受击停顿中按下 | 89 | 96 | 112 | 118 | 118 | 111 / 110 | 144 | 1109423071 |
| 闪避中放局部场 | 11 | 11 | 27 | 33 | 34 | 33 / 21 | 60 | 525554963 |

三条路径均接续命中一次，敌人 120 → 105。第二条先受到 20 点伤害，玩家余 80，另外两条余 100。表中哈希只在同一行的两条执行路径间比较。三次均无步进溢出。普通与局部场分支起手相同，命中时敌人位置和时钟不同。前者进入近身收肩姿态，后者保留正常伸展。

[时序测试](tests/CounterTiming.test.wang) 额外验证了在没有模拟步的 2 ms 帧按下并在后续 15 ms 帧松开，补进两步后主机输入仅消费一次。7 个受击停顿步内闪避和攻击队列分别保持 12 和 20，最终哈希仍为 1109423071。提前 8 tick 闪过敌人攻击可在第 103 tick 反击，造成 30 伤害。额外伤害由战斗判定决定。

## 关闭黑白闪后的提示

[脉冲与提示](src/Pulse.wang) 分开记录提示时钟和闪光限频。关闪、被限频时仍更新提示。切换闪光档位保留提示，重新开局清除提示。[最终帧探针](tests/FinalFrames.wang) 在实时提交后先读原始画面，再做同一状态对照。

- 三组原始画面均与关闪对照逐像素一致，过期脉冲与关闭档峰值相差 0 像素。命中条在 0、100、200 ms 的实际宽度分别为 216、108、0 像素，高 3 像素。
- 正对照在双缓冲后缓冲完成，检测区域变化 804400 像素。恢复关闭档才交换缓冲，未保存或呈现强闪对照。未做光敏合规评估。
- 原双人取消带 480 tick 的普通版和接续版都得到哈希 28441775、摘要 1367817846，丢步 0。

## 三敌人压力

同一个原生玩家、同一开放场地、锁定镜头、双关节飘带、平面动态投影、战斗特效和交错 HUD。压力场沿用多目标取景，不含双人近墙专用前景。两种动作各预热 300 帧，再测 4 轮，每轮 600 tick、300 帧，不读回像素。每帧注入两个固定步。统计相邻 CPU present 返回间隔，包含窗口事件、模拟、绘制与交换等待。

| 动作 | 帧数 | P50 ms | P95 ms | P99 ms | 最长 ms | 超 8.33 ms | 超 16.67 ms |
|---|---:|---:|---:|---:|---:|---:|---:|
| 原动作 | 1200 | 9.243 | 10.351 | 12.486 | 15.521 | 626 | 0 |
| 接上挑 | 1200 | 9.252 | 10.220 | 12.141 | 14.871 | 623 | 0 |

原动作最长帧为第 788 帧，输入与映射合计 9.157 ms。接续动作最长帧为第 710 帧，CPU present 调用 8.580 ms。单次顺序对照不足以证明提速。两条路径在每轮都验证以下条件。

- 第 480 tick 主战斗哈希 1869051459，含侧敌的累计摘要 2052068227。第 600 tick 哈希 2013185605，累计摘要 1628930922。丢步 0，重生 0，闪光 0。
- [三敌人逐步对照](tests/CounterSquad.test.wang) 验证四次接续。第 139 tick 命中主目标，第 319 tick 命中右侧敌人，第 411 tick 挥空，第 529 tick 同时命中三人。四次共 96 个上挑世界步，命中停顿保持刀光 21 个输入步。第 350 tick 的伤害加成属于普通攻击。
- 计时与热身合计 5 轮，接续动作进入 20 次，刀光峰值出现 20 次。两组各有 1500 个前台帧。固定输入的零丢步只描述模拟。60 Hz 环境未测实体 120 Hz、GPU 完成时间、屏幕刷新间隔、实体键鼠或手柄到屏幕的延迟。其他平台及人工游玩未验证。

## 增量测试

在仓根复用示例的本地缓存。严格检查、VM 和 native 均通过，CounterTiming 6 项、CounterSquad 1 项、Pulse 5 项。原生探针与玩家入口分别通过 40 和 46 模块的所有权检查。

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
$oldHome = $env:WANG_HOME
Push-Location ./examples/ChronoArena
try {
    $env:WANG_HOME = Join-Path $PWD 'build/wang-home'
    foreach ($name in 'CounterTiming','CounterSquad','Pulse') {
        $file = "tests/$name.test.wang"
        Invoke-BeProcess $w @('check',$file) 60
        $suite = @('test',$file,'--strict','-j','1')
        Invoke-BeProcess $w $suite 90
        Invoke-BeProcess $w ($suite + '--native') 90
    }
} finally {
    $env:WANG_HOME = $oldHome
    Pop-Location
}
```
