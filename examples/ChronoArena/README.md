# Chrono Arena · 夕照决斗

用 `pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode play` 启动[全身 GLB 决斗](FullBody.md)。Enter 开战，WASD 移动，J 连按三次接终结技，空格闪避。在敌人出手前按 K 弹反，再按 J 追击。可在追击后继续两次 J。见[技能时序与 Agent CLI](SkillTiming.md)。

用 `-Mode glb-proof` 读回 HD 关键帧到 `examples/ChronoArena/build/body-*.png`。用 `-Mode glb-bench` 单独测帧时间，用 `-Mode skill-keys` 复验合成键盘与离线手柄映射。`-Mode play -Rigged` 保留[程序化持剑手](WeaponArm.md)，对应 `-Mode arm-proof`。

用 `pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode combo-proof` 在隔离目录试验[单次出刀的双段命中与闪避取消窗口](ComboTiming.md)。默认前两招每招命中一次。

用 `pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode strike-proof` 在隔离目录把[出刀时刻](StrikeTiming.md)从第 6 步调到第 9 步，验证上挑、刀光、停顿和历史回放。旧开发目录请先用 `-Mode build` 更新四对象索引。

启动后在[玩家菜单](Menu.md)选择黑白闪档位，按 Enter 开战或继续。战斗中按 Esc 返回菜单，菜单中按 Esc 退出。使用 `pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode menu-proof` 复验设置、重启与上挑回放。

用 `pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode candidate` 验证[独立原生玩家](Candidate.md)。加 `-KeepCandidate` 可保留通过验收的本地目录。

用 `pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode dodge-proof` 在隔离副本把[闪避接上挑窗口](DodgeLink.md)从 20 步改为 6 步，验证越界拒绝、原生接招边界与旧回放。

用 `pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode budget-profile` 定位三敌人 HD 回放中越过 8.33 ms 的阶段。`budget-input` 细分前台判断，`budget-proof` 检查五个关键帧，`budget-ab` 在同一窗口对照提前提交。见[同帧归因与实测](BudgetAttribution.md)。

用 `pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode counter-proof` 复验[三种输入时序与关闪提示](CounterDelivery.md)。三敌人对照用 `-Mode stress -Rigged -Enemies 3 -Rounds 4 -Flash 0` 和 `-Mode stress -Counter -Enemies 3 -Rounds 4 -Flash 0`，共用多目标镜头、飘带与投影。

用 `pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode rig-proof -Counter` 复验[原创闪避接上挑、局部减速、命中停顿、投影与贴墙镜头](Counter.md)。交互和固定回放分别用 `-Mode play -Counter`、`-Mode replay -Counter`。

本机有 UnityChan 1.4.0 暂存素材时，可运行 `pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode demo3d-character`。见 [FBX 骨骼角色、HD 与 4K 实测](Character.md)。

用 `pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode rig-proof` 复验[双关节飘带、投影阴影、转身遮挡与 HD 帧时间](Rig.md)。游玩时可选 `-Mode play -Rigged`，固定回放用 `-Mode replay -Rigged`。

用 `pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode input-profile` 查看 [18 敌人输入分项与尖峰](InputProfile.md)。`input-profile-single` 仅用于单窗口对照，常规玩家保留原前台判断。

用 `pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode demo3d` 在原生窗口游玩 [Demo3D 庭院](Orbit.md)。`-Mode demo3d-proof` 验证近墙锁定、转向和两种宽高比的 HUD。另用 `-Mode demo3d-quality` 复验庭院 HD 与 4K 原生缓冲。默认决斗入口保持不变。

在 BlackEngine 根目录运行。需要同级 Wang 的本机编译器、pwsh 7.7+ 和能打开 OpenGL 窗口的 macOS 桌面。首次使用显式解析并核验 wang-gui v0.4.0，锁定提交 `d5f037eefcd5cc2ed35bdf85750c167936e8bda3`。后续读取本例 build 目录的缓存。决斗与 Demo3D 的默认窗口均为横屏 1920×1080，期限 600 秒。普通录制和截图跟随玩家窗口。显式基准与固定像素校验保留各自的测试尺寸。

```powershell
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Prepare
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1
```

用 `pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode acceptance` 一次检查严格入口、默认原生构建、资源拒绝后的首次受击、480 tick 回放、双窗口暂停恢复及[显示模式与合成帧](Output.md)。可用 `BE_FFMPEG` 指定本机支持 photosensitivity 的 FFmpeg。正式锁的主入口已通过严格检查，自动验收返回 0。见 [验证记录与剩余边界](Ownership.md)。

用 `pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode stress -Enemies 24 -Rounds 12` 在原生 HD 窗口预热 300 帧，再采 3600 帧。默认关闭黑白闪，显式加 `-Flash 50` 才开启半强度。运行时保持窗口在前台。见[压力回放、分项耗时与未测项](Pressure.md)。

用 `pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode pressure-proof` 单独复验 3、15、17、18 敌人的输入边沿、战斗摘要和 M4 上 20 个 HD 参考帧。见[固定角度缓存对照](GeometryAB.md)。候选方案在高负载下回退，默认玩家保留原计算。

默认玩家从 `build/bin` 读取主敌人的伤害、停顿和玩家的闪避接招窗口。用 `-Mode enemy-probe` 在原生窗口自动运行到首次受击。默认剩余 80 HP，停顿 7 tick。用 `-Mode preview-combat -Batch (Get-Content ./examples/ChronoArena/tests/CombatBatch.json -Raw)` 预览 37 点伤害、11 tick 停顿。见 [批次应用、移动资源与失败重试](EnemyData.md)。

已有构建且只调整战斗数据时，运行 `pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode import-combat`。该命令只校验并导入 combat 组。修改代码、依赖或背景后仍需 build。见 [缓存命中与所有权检查](Ownership.md)。

从默认出生点复验命中停顿、定向闪避取消和缓存追击，用同一个玩家入口运行以下命令。新环境首次运行可在末尾加 `-Prepare`。窗口自动播放 240 帧后退出，预期输出 `trace=1367817846` 和 `hash=28441775`。详见[逐步对照与复验命令](Replay.md)。

```powershell
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode replay
```

你控制青色剑士。用 WASD 接近，按 J 斩击。红圈填满时敌人出手。按 WASD 加空格定向闪避，不按方向时向后撤。成功避开圈内伤害会开启短暂反击窗口。也可以在蓄力的最后 18 个敌人 tick 内命中，打断敌人并造成至少 30 点伤害。击败对手或倒下后按 R 重新开始，Esc 返回菜单。窗口失焦暂停。

| 操作 | 效果 |
| --- | --- |
| Q | 双方进入四分之一速，持续 240 个不含停顿的外层 tick |
| E | 原地留下半径 2.2 的时间场，持续 360 个不含停顿的外层 tick。场内敌人额外降到四分之一速，离场恢复 |
| F | 命中黑白闪在关闭、50%、100% 之间循环。首次默认关闭，之后读取本地选择，开启会产生快速明暗变化 |
| 空格 | 16 个世界 tick 无敌，42 个世界 tick 冷却 |
| J | 每次按下触发一次。默认第一段在偏移 6 判定前方 1.75 范围。再次按下接回斩，第三次接连续三次判定的终结技 |
| K | 敌人蓄力时看中央计时条，白线进入金色区间可弹反。成功后按 J 追击，再按两次可接回斩和终结技 |

## 三敌人锁定镜头验收

在前台保持 1280×720 窗口。以下两个模式共用默认玩家。第一个做一次有上限的采样，第二个只做像素复验，均使用固定输入。见[场景、时钟、实测与未通过项](Melee.md)。

```powershell
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode melee
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode melee-proof
```

金色菱形标出主锁定敌人，右上主血条下方分别是两名侧翼的血条。两名侧翼独立追击和蓄力。镜头跟随主角和锁定敌人，随两翼位置拉开取景。普通手动游玩仍为单敌人决斗。

`melee` 现逐帧核对输入、模拟、几何、镜头、世界提交、后处理、HUD、present 和帧间记账。`melee-ab` 在同一窗口交替比较两种黑白轮廓计算方式。`melee-proof-b` 单独验收候选路径像素。默认保留 A，命令和实测见[三敌人帧预算](FrameBudget.md)。

## 手柄断开与重连回放

只检查原生焦点切换与映射手柄恢复时，运行 `pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode focus-probe`。保留前台窗口，约定的两个窗口会自动互换焦点。测试程序在本例的 build/focus-probe/build 下生成五张 HD 截图。见 [焦点与手柄恢复验收](Acceptance.md)。

普通玩家使用 [Session](src/Session.wang) 采样前台键盘和 macOS GameController 扩展手柄。默认用手柄西键或左肩连斩，东键弹反，再按西键追击。[按键配置与复验](ActionMapping.md) 说明如何交换绑定。失焦或最小化清空未提交输入，手柄掉线暂停等待，恢复首帧建立基线。按 Esc 可退回菜单，改用键盘。

从仓库根目录执行，无需打开窗口。此模式只执行 [Wang 测试](tests/PadReplay.test.wang)，使用[工程手柄映射](../../docs/player-gamepads.md)后的八位动作掩码和独立键盘队列。扩展按钮和改键请用 `-Mode skill-keys`。

```powershell
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode pad-replay
```

[Pad](src/Pad.wang) 使用设备 ID 和掩码作为两个独立参数。方向位 1、2、4、8 分别表示左、右、上、下。动作位 16、32、64、128 分别绑定斩击、闪避、全局时缓、重开。局部时间场仍用键盘 E。两种来源同时闪避时，按键盘按下时的方向执行一次。其他移动方向按来源合并，反向输入相抵。

- 仅在前台调用 `Sample(device,mask)`。设备离线传 `Sample(-1,0)`，直接换设备也会清除旧手柄的待处理动作。首次连入时采用当前方向，动作键需松开后再按。窗口失焦时分别调用手柄的 `Blur()` 和键盘的 `input.Release`。
- 每个模拟步调用一次 `Step(state,keyboard)`，由它消费两路输入。零步帧只采样。已进入 Combat 的命令保留。手柄断开不影响未消费的键盘动作。
- VM、native 各通过 8 项。混合输入在首刀命中停顿中提交定向闪避、追击、Q 和 E，下一步断开，再换成已按住斩击的设备。与[键盘基准](Replay.md)逐个比较 480 个状态哈希，摘要 `1367817846`、终态 `28441775`。另覆盖提交前掉线、长按重开、键盘或手柄重开保留自定义伤害和停顿、直接换设备、失焦重获、零步后追 8 步与同帧闪避。单独测 Pad 的动作合并规则时不接入 Session 的暂停时钟。

## 时间边界

- `Input.wang` 只在本应用前台游戏窗口采样绑定键，用引擎 Actions 识别边沿。没有物理步的帧会保留动作与闪避方向，追帧时逐次消费。失焦或窗口尺寸归零时清掉宿主待处理输入。已进入 Combat 的命令保留在暂停的战斗状态里。
- `main.wang` 用 GUI 单调微秒换算到 FixedTick 单位并保留余数。每秒 120 个固定输入 tick，单帧最多追 8 步。战斗坐标为千分之一世界单位的整数。一次伤害冻结 7 个外层 tick，继续采集输入。Q、E 的持续与冷却也随命中停顿冻结。全局减速与局部减速通过各自的整数余数叠加，场内敌人最低为正常速度的 1/16。
- `Arena.wang` 复用 Demo3D 的 Wmath 摄像机和 Anime3D 色阶。远景为原创静态生成插画，平台、角色、武器和技能范围是带深度的动态三角形。位置用 FixedTick.LerpQ 插值。玩家动作、刀光与命中碎片跟随世界，敌人蓄力和步态跟随敌人时钟，时间场光圈按外层 tick 旋转。
- `Pulse.wang` 在未缩放视觉时钟上将两次黑白闪起点隔开至少 500 ms。关闪、切档或手动重开立即熄灭，保留限频。被抑制的命中不会延长脉冲。`Impact.wang` 在世界绘制后执行全屏滤镜，前 18 ms 保持峰值，100 ms 归零。HUD 最后提交，每次伤害都能更新提示。冷却条直接显示对应战斗状态。回放用明确的帧时标代替墙钟。

## 增量复验

先按变化文件选择[无窗口检查](FullBody.md#增量无窗口检查)。本批相关检查全部通过后，再从下方按需选取受影响的单个场景。开发窗口与回读需要可见桌面。截图位于 `examples/ChronoArena/build/`。

```powershell
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode chain
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode hud-ab
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode smoke
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode probe
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode bench
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode record
```

- chain 在 VM 和 native 跑 5 项操作链测试，再单独编译并运行 12 轮前台 AppKit 合成事件。保持窗口前台，不操作按键。详见[操作链实测与未验项](Acceptance.md)。
- hud-ab 在同一窗口对照两种技能栏绘制顺序，每段预热和采样各 180 帧。详见[交替对照、共享引用失败用例与工具链来源](Verification.md)。
- 单独运行 `pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode shared` 可复现共享引用回归，无需打开窗口。当前 VM 两项通过，native 两项失败，进程返回非零。
- smoke 通过真实窗口和动作映射执行固定输入，输出 duel、strike、ink、restored、field、evade 六张 PNG。同一命中帧离屏对照黑白开关，恢复彩色后才呈现。检查最终哈希和闪避。
- probe 走实际前台输入与实时时钟，在窗口保持前台运行 361 帧。跳过预热 60 帧，测 300 帧，最后一帧才读回 native.png。若窗口无法获取焦点，退出时会报告失败。
- bench 固定每次渲染推进两个输入 tick，先预热 180 帧，再跑三次 180 帧战斗。每轮都验证 360 tick、166 世界步、74 敌人步、2 次命中与哈希 458928876。该模式的模拟时长独立于实测帧间隔。
- record 复用同一输入带，每三帧输出一次 PNG。可选用本机 img2webp 合成三秒回放。模式会覆盖同名文件，序列共约 222 MB。

```powershell
$frames = @(0..59 | ForEach-Object { "examples/ChronoArena/build/replay-$($_*3).png" })
img2webp -loop 0 -lossy -q 86 -m 4 -d 50 @frames -o examples/ChronoArena/build/duel.webp
```

单测与图形探针从仓库根目录执行。先完成一次 `-Prepare`。本地按键探针在进程内部的 AppKit 队列注入事件，未向系统其他应用发送键盘事件。

```powershell
. ./scripts/guard.ps1
. ./tools/resolve-gui.ps1
$w = Get-Wang
$prior = $env:WANG_HOME
Push-Location examples/ChronoArena
try {
    $env:WANG_HOME = (Resolve-Path build/wang-home).Path
    [void](Get-BeGuiRoot -Editor $PWD.Path)
    foreach ($file in 'tests/Combat.test.wang','tests/Input.test.wang') {
        Invoke-BeProcess $w @('test',$file,'-j','1','--strict') 90
        Invoke-BeProcess $w @('test',$file,'-j','1','--strict','--native') 90
    }
    Invoke-BeProcess $w @('build-bin','tests/InputMacProbe.wang','--backend','native','--no-plugins','-o','build/input') 90
    Invoke-BeProcess (Resolve-Path build/input/chrono-arena).Path @() 60
    Invoke-BeProcess $w @('build-bin','tests/ImpactProbe.wang','--backend','native','--no-plugins','-o','build/impact') 90
    Invoke-BeProcess (Resolve-Path build/impact/chrono-arena).Path @() 60
} finally {
    $env:WANG_HOME = $prior
    Pop-Location
}
```

## macOS Apple M4 初次基线

2026-12-21，本机 Wang native AOT，1280×720 OpenGL 窗口，默认黑白闪关闭。时间单位为毫秒。相邻 present 返回之间包含轮询、模拟、提交和等待，未单独测量 GPU 执行时间、物理刷新率或输入到显示延迟。两组均未观测到超过 16.667 ms 的间隔，固定步进溢出为 0。短样本不能证明持续 120 Hz。

| 路径 | 样本 | 平均 | P50 | P95 | P99 | 最大 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 实时原生输入，无人工操作 | 300 | 8.333 | 7.359 | 10.866 | 10.910 | 10.956 |
| 固定战斗回放 | 540 | 8.333 | 7.819 | 10.832 | 10.909 | 11.074 |

从轮询后到 present 前的逻辑与提交平均分别为 5.555 和 5.524 ms。加入抗锯齿、辉光和暗角之前，同机同一战斗带平均间隔 8.336 ms、P95 11.537 ms，逻辑与提交平均 4.498 ms。采样存在调度差异，不能推断滤镜提升帧率。

战斗 VM/native 各 8 项，输入各 6 项。60、120、144、240 Hz 虚拟渲染节奏的回放哈希一致。原生合成探针覆盖 11 个按键、双窗口和应用失焦。独立黑白探针比较 911,352 个世界像素及 HUD，禁用、过期和恢复对照相同。整合命中 CRC32 为 3380194071，黑白对照为 1708890283，恢复为 3380194071。

当前是单敌人原型，使用程序化分节模型。实体键盘长按、手柄、长期帧稳定性、默认战斗的 4K、Windows、Linux、移动端和 Web 均未验证。实时按键宿主只实现 macOS，其他系统明确报错。主入口原 12 条所有权诊断已清零，操作链新增测量、分项归因与生产验收缺口见[最新记录](Acceptance.md)。
