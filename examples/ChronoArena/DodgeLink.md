# 闪避接上挑的输入窗口

当前候选增加了[出刀时刻](StrikeTiming.md)，共七个文件。下方原生对照表记录此前的六文件版本。使用原始偏移 6 可复验表中的第 23 步判定。

[闪避接招资产](assets/Player/DodgeLink.asset) 使用 GUID `09f220fab9c244b8879b9e6b2fe3fc2c`，绑定到 [combat 目录](assets/combat.catalog.json) 的 `dodge-link`。整数 `dodgeBufferTicks` 允许 1–20，默认 20。计入按下当步，按玩家世界步倒计时。命中停顿或全局慢速没有推进世界时保留请求。敌人的局部减速不改变玩家时钟。

闪避起步时已有攻击缓存只会缩短。普通攻击仍有 20 步缓存。第 1 步闪避，第 17 步可以再次攻击。上挑要求恰在结束闪避时起手，`--counter` 显示接续动作。配置不改变闪避时长、命中值或普通斩时长。

## 先在隔离副本验证

在仓根运行，沿用已核验的 GUI 缓存。默认测试退出即清理。要保留可玩的六步候选，给第一条命令追加 `-KeepCandidate`。

```powershell
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode dodge-proof
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode candidate
```

第二条使用工程已保存的参数，原始伤害和停顿须为 20 和 7。两条都使用 [普通玩家](src/main.wang)。用输出的 `local_player` 路径代替下方路径可启动新候选。在菜单按 Enter，移动时按空格闪避，落地前按 J。也可传 `--dodge-proof` 运行固定输入，传 `--counter-replay` 运行历史轨迹。

```powershell
. ./scripts/guard.ps1
$player = (Resolve-Path ./examples/ChronoArena/build/dodge-6-5cdde7ba5c7b).Path
Push-Location $player
try {
    Invoke-BeProcess "$player/chrono-arena" @('--counter') 600
} finally { Pop-Location }
```

## 在工程内预览与应用

下例在示例目录执行。首次使用或从旧版本升级时先运行 `pwsh -NoProfile -File ./run.ps1 -Mode build`。前四行仅预览，随后两条命令应用并检查结果。应用会修改源资产、目录及 `build/bin` 的 WAL1 索引。若只需隔离实验，使用上面的 `dodge-proof`。

```powershell
$batch = Get-Content ./tests/DodgeLinkBatch.json -Raw
$preview = pwsh -NoProfile -File ./run.ps1 -Mode preview-combat -Batch $batch | ConvertFrom-Json
if ($LASTEXITCODE -or !$preview.ok) { throw 'Preview failed' }
$preview
pwsh -NoProfile -File ./run.ps1 -Mode import-combat -Batch $batch -ExpectedIndexSha256 $preview.indexSha256
if ($LASTEXITCODE) { throw 'Import failed' }
pwsh -NoProfile -File ./run.ps1 -Mode play -Counter
```

[批次](tests/DodgeLinkBatch.json)复用 Agent CLI 的 `data.set-int`。移动源文件及侧车后，编辑计划要使用新路径。改回字符串 `"20"` 后重新预览并应用即可恢复默认值。玩家启动时加载，R 或手柄重开保留启动值。已运行窗口与独立候选不随工程变化。没有代码热重载或线上更新。校验失败发生在写源文件前，写盘中断的恢复范围见[批量应用](EnemyData.md)。

## 2026-12-22 原生对照

macOS Apple M4，OpenGL 1280×720。Wang release `fb8343f68d1a`，GUI v0.4.0。严格检查 52 模块通过。两个目录各含六个文件，程序 SHA-256 均为 `5cdde7ba5c7b542bf95eac1b3c67173160a109e49d48234d1326a2aa15a9c2c8`。背景、伤害和停顿对象相同，变化限于索引和闪避对象。每个窗口各跑三段 24 tick 合成按键，共 36 帧，零丢步。[固定输入](src/DodgeTrial.wang)走玩家输入映射、Session.Step 和接续姿势判断。

| 攻击按下的世界步 | 默认 20 步 | 修改为 6 步 |
| --- | --- | --- |
| 11 | 第 17 步上挑 | 缓存过期，无攻击 |
| 12 | 第 17 步上挑 | 第 17 步上挑 |
| 18 | 普通斩 | 普通斩 |

- 默认索引摘要前缀 `3ab808161386`，预览和应用后的六步索引均为 `887a8f6e733b020e53420e58de0441cdcdadb3f89fbacb380d46e421610fa6ee`。
- 两次同时提出伤害 37、停顿 11 和越界窗口 0 或 21。均报告 `combat/dodge-link dodgeBufferTicks outside 1..20`。11 个源文件、已安装的索引和 3 个对象逐一比对未变。随后从该组启动六步候选。错用另一批次的预览摘要也被拒绝。
- 六步目录运行旧 `--counter-replay`，默认目录运行 `--verify-player`。均为 240 帧、480 tick、2 次命中、1 次取消、21 个冻结 tick、轨迹 1367817846、哈希 28441775、零丢步。默认目录关闪时两次命中提示宽度均为 216、108、0 像素。
- [窗口](tests/DodgeBuffer.test.wang)、Replay、CancelWindow、EnemyCombat、CounterSquad 在 VM 和 native 各通过 18 项，[资源](tests/EnemyAsset.test.wang)各通过 9 项。未测实体按键、手柄、显示延迟、持续 120 Hz、4K 和其他平台。
