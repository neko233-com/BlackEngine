# 出刀时刻与动作采样

[PlayerStrike.asset](assets/Player/PlayerStrike.asset) 的 GUID 为 `33797f837beb4965ad256fae7cff8c78`，对应 WAL1 条目 `player-strike`。整数 `strikeOffsetTicks` 默认 6，可调 1–22。普通斩和闪避后的上挑共用本次判定。命中仍要求距离和朝向满足条件。

## 复验

从仓根运行，使用已验证的 GUI 缓存。前两条分别在隔离副本调整出刀时刻和闪避接招窗口，结束后自动清理。第三条只画五组对照帧。

```powershell
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode strike-proof
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode dodge-proof
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode budget-proof
```

要修改开发工程，先在示例目录执行 `pwsh -NoProfile -File ./run.ps1 -Mode build` 生成当前程序和四对象索引。沿用[批量预览与应用](DodgeLink.md#在工程内预览与应用)，将批次换成 [tests/StrikeBatch.json](tests/StrikeBatch.json)。预览 JSON 中检查 `strikeOffsetTicks` 和 `indexSha256`。导入时传同一批次和摘要。将批次值改回字符串 `"6"` 后重新预览、应用即可恢复。交互玩家下次启动时读取，键盘和手柄重开一局沿用启动配置。旧三对象组缺少此项会报告 `combat/player-strike missing entry`。本入口不做运行中刷新、代码热重载或线上更新。

## 时钟

- [战斗](src/Combat.wang)按世界步把起手计作 0，结束为 23。只在世界推进时判定一次。主敌人和侧翼按同一时刻分别判碰撞。取消从判定后首个推进步开放。敌人反击窗口仍按敌方蓄力计算。
- [公共模块](../../packages/action-timing/src/ActionTiming.wang) 的整数差决定事件前后。浮点采样将起手、出刀、结束分别映射到参考帧 0、6、23，区间内线性插值。默认逐帧恒等。普通斩使用刀角和拖尾，[上挑](src/CounterPose.wang)还采样躯干、手腕与近身姿势。渲染不推进攻击。
- 输入每秒 120 步。全局时缓每四步推进一次世界，局部场只减慢场内敌人。命中停顿时可收输入，刀光和姿势保持，伤害不会重复。

## 2026-12-22 本机证据

macOS Apple M4，OpenGL 1280×720，Wang release `fb8343f68d1a`，GUI v0.4.0。严格检查 53 模块通过。默认索引前缀 `a2b0c1d06534`，偏移 9 的预览与应用同为 `527ed1d510ffbe59a7af5f605accf1475e34850c3e51b4b9879b097f6ab02676`。两次混合批次先改敌人参数，再提交越界值 0 或 23，均返回 `combat/player-strike strikeOffsetTicks outside 1..22`。13 个源文件、索引和四个对象按 SHA-256 核对未变。

| 隔离候选 | 接招窗口 | 按 J 的世界步 | 起手 | 命中与刀光峰值 | 命中后 HP | 停顿 |
|---|---:|---:|---:|---:|---:|---:|
| 默认出刀偏移 6 | 6 | 12 | 17 | 23 | 105 | 7 |
| 修改出刀偏移 9 | 20 | 11、12 分别重开 | 17 | 26 | 105 | 7 |

两组第 18 步按下均为普通斩。每组从空工作目录运行同一七文件结构的玩家，程序 SHA-256 前缀 `9b0c04a6f3a5`。两次历史 `--counter-replay` 均固定原值，240 帧、480 tick、2 次命中、1 次取消、21 个冻结 tick、轨迹 1367817846、哈希 28441775、零丢步。

默认 `-Mode candidate` 首次受击在 tick 154，剩余 80 HP。关闪后两次提示宽度均为 216、108、0 像素，原始回放摘要相同。三敌人默认画面在 tick 52、116、140、350、530 的 CRC32 逐一匹配[改动前记录](BudgetAttribution.md)，本次每对 921600 个 RGB 像素差异为零。普通斩烟测中命中与恢复 PNG 的 SHA-256 前缀均为 `cb020e355a58`，临时图片已清理。

定向 `wang test --strict -j 1` 与追加 `--native` 各 27 项通过。包括 [资源 11 项](tests/EnemyAsset.test.wang)、[接招与重开 6 项](tests/DodgeBuffer.test.wang)、[姿势 7 项](tests/CounterPose.test.wang)、[偏移与双目标 3 项](tests/StrikeTiming.test.wang)。覆盖全部 22 个偏移的采样端点与单调性，偏移 9 下全局时缓叠加停顿时，命中姿势连续保持 11 个输入样本。

以上为 v1 单次判定的脚本输入记录。未测实体控制器、物理显示间隔和其他平台。v2 保留原 GUID 和单次命中默认值，另见[双段斩和可编辑取消窗口](ComboTiming.md)。
