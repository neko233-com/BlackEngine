# 从独立目录启动夕照决斗

2026-12-22 在 macOS Apple M4 的 1280×720 原生窗口验收。使用 [run.ps1](run.ps1) 和正常的 [src/main.wang](src/main.wang)，同一份可执行文件可直接游玩、检查受击和验证回放。沿用锁定 GUI v0.4.0 与同级 release Wang。无需下载角色包，也不执行安装、签名或打包。

## 复验和启动

在仓根使用已验证的 GUI 缓存。默认清理临时目录。需要保留可玩目录时，在命令末尾加 `-KeepCandidate`，输出 `local_player`。目标按可执行文件哈希前 12 位命名，已存在时不覆盖。重复验收可省略保留参数。

```powershell
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode candidate
```

当前[全身 GLB 玩家](FullBody.md)严格检查通过 84 个模块。独立目录共九个文件，包括可执行文件、`Dusk.png`、`combat.tsv` 与 `character.tsv`、含 [PlayerStrike](SkillTiming.md) 的四个战斗对象和一个按 SHA-256 命名的 GLB。运行前后核对文件集合和摘要。技能或双击试验选择保留候选时，截图放在同级 `-captures` 目录，输出 `local_captures`。

M4 HD 候选可执行文件 SHA-256 为 `47eba837563c5013e7eb2d4fe8e2bf219794a8d63c7e0b490c18439fbc237982`。缺战斗索引、背景、角色索引、角色对象以及角色末字节损坏时，玩家在开窗前分别拒绝。恢复后第 154 步受到 20 点伤害，剩余 80 HP。空工作目录、空编译器缓存、明确指定候选为文件根时，480 步回放哈希 28441775，零掉步。关闪状态下，第 40、140 步的整帧 CRC32 为 2841260689、2099566527。命中提示宽度均按 216、108、0 像素衰减。

该摘要标识本次独立候选。后续弹反距离、双受击提示和材质参数检查的增量证据见[全身角色](FullBody.md)。以下命令中的 `$player` 换成实际输出的 `local_player`。保持原目录结构，启动时以候选目录为工作目录。普通工程调试仍使用 `-Mode play`。

```powershell
. ./scripts/guard.ps1
$player = (Resolve-Path ./examples/ChronoArena/build/candidate-47eba837563c).Path
Push-Location $player
try {
    Invoke-BeProcess "$player/chrono-arena" @() 600
} finally { Pop-Location }
```

## 早期候选与文件根修复

[通用 Project 玩家](../../tools/player.ps1)要求资产图和 gameplay 入口。本例使用独立的 Wang 主程序，复用增量编译与 [WAL1 导入](EnemyData.md)。先严格检查，再按原生参数 `--backend native --no-plugins` 构建。此前的六文件候选包含以下内容。

- `chrono-arena`，本轮 SHA-256 为 `5cdde7ba5c7b542bf95eac1b3c67173160a109e49d48234d1326a2aa15a9c2c8`。
- 原创背景 `assets/Dusk.png`，导入前核对原图哈希。
- `assets/libraries/chrono-arena/combat.tsv`，索引摘要为 `3ab80816138605cfabbd202d69dc9280e099495c9e841cc8bbd2bcff37153f01`。
- [战斗加载器](src/EnemyAsset.wang)按索引和内容哈希读取三个 `.asset` 文件，分别控制伤害、命中停顿和[闪避接上挑的输入窗口](DodgeLink.md)。

角色、场景几何和特效由 Wang 绘制。候选不带源码、编译器、中间对象、GUI 缓存、测试程序、字体文件或第三方模型。系统提供 AppKit、OpenGL 和字体。对本次可执行文件使用 `otool -L` 仅列出系统 libSystem，运行时仍会加载系统图形框架。

## 首次失败和修复

从空工作目录启动旧玩家时，索引已随程序放好，仍报 `combat/oni missing or unreadable WAL1 index ./assets/libraries/chrono-arena/combat.tsv` 并退出 1。Wang 的文件根默认取启动目录。仅传入可执行文件旁的绝对路径仍会被文件根限制拒绝。另一个问题是原生纹理加载器按工作目录查找背景。

现在两者共用 `Sys.FsRoot()`。候选验收先直接从候选目录启动，再从独立空目录启动，并仅为后一次进程指定 `WANG_SANDBOX` 为候选目录。已有外部文件根配置时入口会报告冲突，结束后恢复启动环境。手动从其他目录启动同样需要明确指定该根。未提供自动推断任意启动位置的能力。

## 六文件候选实测

本次严格检查 52 个模块通过。缺索引、缺背景均在开窗前拒绝。默认候选第 154 tick 首次受击，剩 80 HP，停顿 7 tick。从空目录完成 480 tick，哈希 28441775，轨迹 1367817846，零丢步。关闪下两次提示均从 216 像素缩至 108 再归零。两次峰值 CRC32 分别为 2885930022、4227376640。与六步候选的比较见[接续验收](DodgeLink.md)。

## 历史五文件候选记录

原目录 `candidate-9f50534bfac1` 与下列证据使用旧的双对象索引。升级源码后应重新构建并导入完整四对象组。

[提示与闪光时钟](tests/Pulse.test.wang)的五项测试在 VM 与 native 各通过 5/5。覆盖关闭档、重新启用、重复打击、冷却和提示的独立计时。借用上方仓根命令已加载的 guard 复验。

```powershell
$w = Get-Wang
Push-Location ./examples/ChronoArena
try {
    $test = @('test','tests/Pulse.test.wang','--strict','-j','1')
    Invoke-BeProcess $w $test 50
    Invoke-BeProcess $w ($test + '--native') 65
} finally { Pop-Location }
```

- Wang SHA-256 前缀 `FB8343F68D1A`，严格所有权检查 48 个模块通过。索引和背景分别缺失时，两次都在创建窗口前给出对应诊断并退出 1。
- 正常导入的伤害为 20，停顿为 7 tick。`--enemy-probe` 在第 154 tick 首次受击，生命值 80。另将候选复制到仓库外带空格与中文名的临时目录，逐个核对五份哈希，直接从该目录启动，不指定文件根，空 Wang 缓存无写入，得到同一受击结果。外部临时副本已清理。
- 空目录的 `--verify-player` 读取实际两个对象，要求原始平衡参数。输入使用 [480 tick 轨迹](src/Replay.wang)。240 帧、2 次攻击、1 次取消、21 个冻结 tick、哈希 28441775、轨迹 1367817846、丢步 0。普通 `--replay` 仍使用历史参数。
- 全程强度为零，触发全屏闪光 0 次。[后缓冲读回](src/Capture.wang)在交换前检查三行连续琥珀色像素。首个呈现命中的模拟 tick 为 40 和 140，第二次实际命中在 139。每次都以强度零重绘脉冲峰值时刻，与已过期脉冲的整帧 CRC32 一致。

| 命中后显示时间 | 第一次采样 tick | 第二次采样 tick | 每行宽度 | 两次整帧 CRC32 |
|---|---:|---:|---:|---|
| 0 ms | 40 | 140 | 216 | 2885930022 / 4227376640 |
| 100 ms | 52 | 152 | 108 | 未采集 |
| 200 ms | 64 | 164 | 0 | 未采集 |

另用只有背景图的开发目录运行 `--smoke`，360 tick 哈希 458928876，零丢步，恢复帧与受击帧同为 3380194071。测试读回使用固定模拟时钟，不计入性能数据。未实测无参数交互游玩、实体输入、持续 120 Hz、光敏合规及其他平台。
