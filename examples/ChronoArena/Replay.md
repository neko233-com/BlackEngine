# 固定步长闪避取消回放

在 BlackEngine 根目录执行。首次使用按 [README](README.md) 准备锁定的 GUI。此模式走普通 [玩家入口](src/main.wang) 的 `--replay`，自动按外层 tick 注入[动作序列](src/Replay.wang)，无需手动操作。

```powershell
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode replay
```

## 从默认出生点到第二次命中

外层每秒 120 步。按键索引从 0 开始，前 33 步按住 D，第 33 号输入按 J，第 40 号输入同时按下 D、空格、J、Q、E，在同一个模拟步执行前全部松开。表中 tick 为执行后的累计步数。攻击和闪避缓存只消耗世界步。

| 外层 tick | 必须观察到的战斗状态 |
| --- | --- |
| 40 | 首刀命中，进入 7 步停顿 |
| 41–47 | 闪避方向向右，闪避与追击各余 12、20 步。世界和敌人时钟冻结，Q、E 等待生效 |
| 48–50 | Q、E 生效，世界步尚未到达，缓存保持 |
| 51 | 恢复的首个世界步向右闪避，位移 120 千分单位，取消后摇，追击余 19 步 |
| 115 | 闪避结束，追击起手一次 |
| 139–146 | 第二次命中，敌人时钟保持第 44 步，四分之一速的余数保持 2 |
| 295–414 | 全局时缓结束，场内 120 个世界步只推进 30 个敌人步 |
| 415–416 | 时间场结束，敌人每个世界步推进一次 |

[边界测试](tests/CancelWindow.test.wang) 还对照了首刀命中前缓存的闪避。首刀伤害必须结算，停顿后才可取消。分别在攻击状态剩余 20 和 21 步、闪避冷却剩余 12 和 13 步时输入，前者在首个可用步执行，后者过期。

## 增量复验

```powershell
. ./scripts/guard.ps1
. ./tools/resolve-gui.ps1
$w = Get-Wang
$sample = (Resolve-Path ./examples/ChronoArena).Path
$prior = $env:WANG_HOME
try {
    $env:WANG_HOME = Join-Path $sample 'build/wang-home'
    [void](Get-BeGuiRoot -Editor $sample)
    foreach ($name in 'CancelWindow','HudDefault','Replay') {
        $test = @('test',"$sample/tests/$name.test.wang",'--strict','-j','1','-v')
        Invoke-BeProcess $w $test 90
        Invoke-BeProcess $w ($test + '--native') 90
    }
} finally {
    $env:WANG_HOME = $prior
}
```

Apple M4、macOS、1280×720 OpenGL，使用[正式 Release 编译器与锁定 GUI](Verification.md)。VM 和 native 各通过 8 项，含 3 项取消边界、2 项 [HUD 默认值](tests/HudDefault.test.wang)、3 项[回放和暂停](tests/Replay.test.wang)。60、120、144、240 Hz 虚拟渲染节奏与一次零步后追 8 步的场景分别经过 240、480、576、960、474 帧。各自用 120 Hz 单步基准逐个核对 480 个状态哈希。日志中的 `hz=0` 标识追帧场景。

玩家实测每帧 2 个固定步，最终状态和逐步摘要均与两种测试后端一致。

```text
ChronoArena Apple M4 1280x720 frames=240 focused=0 tick=480 world=279 enemy=142 hits=2 hash=28441775 dropped=0
cancel_replay trace=1367817846 attacks=2 cancels=1 frozen=21 hud=interleaved
```

回放跳过实体按键轮询，故 `focused=0`。独立实时 probe 在前台运行 361 帧，溢出 0，读回 CRC32 为 1200771889。原 smoke 哈希 458928876，五张 PNG 与同名基线逐字节一致，第六张 restored 与 strike 逐字节一致。未实测窗口最小化、实体输入、显示延迟、持续目标帧率、4K 和其他平台。

本机直接从 Desktop 目录启动 PowerShell 受阻。实测用临时目录逐字复制启动脚本、项目清单和锁文件，链接工作区源码、资源和缓存。复用了已核验 GUI 和两个 AOT 运行时对象。`package-graph` 遇到 Git 依赖返回 `E_CHECK_SESSION_NONLOCAL`，本次重新构建玩家。

正式 `wang check src/main.wang` 仍报 12 条 `E_BORROW_ESCAPE`，其中 Actions 2 条、FixedTick 1 条、锁定 GUI 8 条、内置 PNG 1 条。[共享引用回归](tests/SharedReference.test.wang) 的 native 失败独立记录在 [Verification](Verification.md)。本轮未改编译器或依赖锁。
