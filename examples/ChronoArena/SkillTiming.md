# 连招、弹反与技能时序

从仓根运行，按 Enter 开战。首次打开黑白闪默认关闭。

```powershell
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode play
```

**J → J → J** 依次打出斩击、回斩、持续终结技。每次按下只产生一个边沿。可以在命中停顿中提前按下一招。前两段基础伤害 15、18，第三段默认在动作偏移 6、10、14 各判定一次，基础伤害 6、6、18。每次重新检查每个目标的位置和朝向。HUD 的分数显示已经释放的次数，挥空也计入。

**K → J → J → J** 在敌人即将命中时弹反。白线进入中央计时条的金色区域后按 K。成功触发金色护环，免伤并停顿 6 步，接下来 36 个世界步内可用 J 打出 36 点追击，再接回斩和终结技。失误后有 12 步恢复，K 冷却 36 步。时间场内的提示考虑敌人剩余的四分之一步相位，按当前时缓估算，敌人离场或时缓结束会重新计算。

闪避、弹反和接招共用一个闭区间，满足条件时按此顺序优先。终结技可以闪避或弹反取消，不能再接第四段。过窗的输入如果仍在缓存内，可以在恢复空闲后触发新动作。

## 编辑同一项资源

[PlayerStrike v3](assets/Player/PlayerStrike.asset) 沿用 GUID `33797f837beb4965ad256fae7cff8c78`。v1、v2 保留各自的旧行为。v3 按下表顺序存储九个整数，动作起手为偏移 0，末步为 23。

| 字段 | 默认 | [SkillBatch](tests/SkillBatch.json) | 用途 |
|---|---:|---:|---|
| strikeOffsetTicks | 6 | 6 | 前两段与追击的第一击 |
| secondOffsetTicks | 0 | 0 | 同一招内的第二击，0 关闭 |
| cancelOpenTicks | 0 | 15 | 0 表示当前招最后一次判定后的第一步 |
| cancelCloseTicks | 23 | 18 | 闭窗步，包含该步 |
| activeStartTicks | 6 | 5 | 终结技首次伤害 |
| activeEndTicks | 14 | 13 | 终结技最后一次伤害 |
| pulseEveryTicks | 4 | 2 | 正整数，必须整除首尾之差 |
| notifyTicks | 3 | 2 | 每招一次刀光通知，可取 0，最迟与首击同时 |
| parryTicks | 6 | 5 | 弹反有效世界步数，范围 1–12 |

在示例目录预览批次。以下第一段只读，第二段会将同一份修改写入工程和开发玩家。

```powershell
$batch = Get-Content ./tests/SkillBatch.json -Raw
$preview = pwsh -NoProfile -File ./run.ps1 -Mode preview-combat -Batch $batch | ConvertFrom-Json
if ($LASTEXITCODE -or !$preview.ok) { throw 'Preview failed' }
$preview
```

```powershell
pwsh -NoProfile -File ./run.ps1 -Mode import-combat -Batch $batch -ExpectedIndexSha256 $preview.indexSha256
if ($LASTEXITCODE) { throw 'Import failed' }
pwsh -NoProfile -File ./run.ps1 -Mode play
```

还原时按批次顺序将七项字符串值设为 6、14、4、3、0、23、6，重新预览并使用新摘要。配置在启动时读取。运行中重开沿用本次配置。每个动作的事件按世界步发出，动画用独立的采样曲线。只改通知时刻不会改变战斗哈希。

## 本地复验

以下命令在仓根使用现有 GUI 缓存。第一条在隔离副本上应用批次，第二条使用工程的出厂配置，需保持窗口在前台。

```powershell
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode skill-proof
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode skill-keys
```

2026-12-22，macOS Apple M4，OpenGL 1280×720。[全身 GLB 玩家](FullBody.md)严格检查通过 84 模块。7 项编辑预览和实际索引 SHA-256 同为 `f1fec1a80c48dd023224e36f1f1013f7eedc9db107131bb36f3ce8700d9a74b9`。倒置区间、末击错位、通知过晚、提前取消和零长度弹反均被拒绝。每次核对 18 个文件，未发现写入。

| 固定输入 | 命中 | 玩家 / 敌人 HP | 末步战斗哈希 |
|---|---:|---:|---:|
| 150 按 K，155、168、190 按 J，227 缓存空格 | 7 | 100 / 24 | 2075449825 |
| 149 按 K，窗口早一拍结束 | 0 | 80 / 120 | 1916263610 |
| 前 32 步向右，33、40、62 按 J | 7 | 100 / 45 | 1959412326 |

三条轨迹的严格 VM、native 和独立玩家一致。玩家共 251 帧，零掉步。第一条在输入步 235 闪避取消。编辑后五次终结判定对应动画 60、80、100、120、140 ms。`-KeepCandidate` 会分开保留运行目录及 148、152、156、168、208、218 六张后缓冲 PNG。历史 480 tick 哈希 28441775、轨迹 1367817846、零掉步。三敌人五帧 CRC 沿用[历史记录](BudgetAttribution.md)。

独立 AppKit 探针在进程内投递 K、J、J、J，经前台窗口和 Session 读取。出厂配置弹反 1 次、命中 5 次、双方 HP 100 / 36，哈希 656576313。未测实体输入、显示延迟、持续帧率或其他平台。旧八位掩码不变，新增[手柄东键弹反及独立改键](ActionMapping.md)。
