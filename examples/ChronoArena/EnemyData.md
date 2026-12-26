# 用 Agent CLI 批量调整主敌人伤害与命中停顿

[Oni.asset](assets/Enemies/Oni.asset) 是 EnemyStats v1 的 DataAsset。整数 damage 取 1–100。资产内 id 与 .meta 使用同一 GUID，[combat.catalog.json](assets/combat.catalog.json) 把该 GUID 绑定到 oni。默认值 20。

[OniImpact.asset](assets/Enemies/OniImpact.asset) 是 EnemyImpact v1。整数 hitStopTicks 取 1–24，默认 7。它只控制主敌人击中玩家后的停顿。玩家主动打击仍停顿 7 tick。运行时要求同一个 WAL1 索引恰好包含 oni、oni-impact、dodge-link 和 [player-strike](StrikeTiming.md)。

[DodgeLink.asset](assets/Player/DodgeLink.asset) 是 DodgeLink v1。整数 dodgeBufferTicks 取 1–20，默认 20。见[接招边界与三资源验收](DodgeLink.md)。

## 先预览，再应用

在已准备 GUI 缓存的示例目录执行。下例的 import 会修改项目源资产和目录摘要，建议使用测试副本。只查看结果可停在 `$preview`。

```powershell
pwsh -NoProfile -File ./run.ps1 -Mode build
if ($LASTEXITCODE) { throw 'Build failed' }
$batch = Get-Content ./tests/CombatBatch.json -Raw
$preview = pwsh -NoProfile -File ./run.ps1 -Mode preview-combat -Batch $batch | ConvertFrom-Json
if ($LASTEXITCODE -or !$preview.ok) { throw 'Preview failed' }
$preview
pwsh -NoProfile -File ./run.ps1 -Mode import-combat -Batch $batch -ExpectedIndexSha256 $preview.indexSha256
if ($LASTEXITCODE) { throw 'Import failed' }
```

[批次文件](tests/CombatBatch.json) 使用现有 Agent CLI 的 `batch`。两个 value 都写成十进制字符串。预览在临时目录执行编辑和导入，用玩家的 EnemyAsset.Load 校验整组，返回 damage、hitStopTicks、dodgeBufferTicks 和候选 WAL1 索引摘要。更改文件名后要更新编辑计划中的 path，目录仍按 GUID 引用。不传 -Batch 时校验已保存的项目文件。

可在应用前把第二个值改成 25 验证拒绝路径。以下命令应返回非零退出码并指出 `combat/oni-impact hitStopTicks outside 1..24`。用上面的正确批次重试即可。若提示预览过期，请重新预览并核对结果。

```powershell
$bad = $batch.Replace('"11"','"25"')
pwsh -NoProfile -File ./run.ps1 -Mode import-combat -Batch $bad
if (!$LASTEXITCODE) { throw 'Out-of-range batch accepted' }
```

批次缺文件、配置越界或候选摘要不符时，导入在修改源文件前停止。有效批次逐文件替换源资产与目录，最后在导入锁内再次检查目标摘要并原子切换单个 combat.tsv。源文件之间没有跨文件事务。遇到写盘中断或并发修改时，先核对源文件及摘要，再重新预览。运行时仍以最后成功切换的索引为准。

这是显式的本地开发资源刷新。import 不构建或启动玩家。现有窗口与 R 重置沿用启动时的配置。重新从 build/bin 启动才读取新内容。流程不涉及代码热重载、线上签名热更或发行包。

## 历史双资源批次实测

macOS Apple M4，原生 OpenGL 1280×720，锁定 GUI v0.3.3。所有首次受击均在第 154 tick。

| 操作 | 伤害 / 停顿 tick | 剩余 HP | 状态哈希 |
| --- | ---: | ---: | ---: |
| 默认构建，预览后未应用 | 20 / 7 | 80 | 1580717157 |
| 应用示例批次 | 37 / 11 | 63 | 1986334041 |
| 第二项越界、预览过期、目录漏项被拒后 | 37 / 11 | 63 | 1986334041 |
| 修正并重试 | 61 / 9 | 39 | 48925751 |
| 清空测试副本的内容目录后正常 build | 61 / 9 | 39 | 48925751 |
| 再应用示例，移动第二项至 assets/Balance/Heavy.asset 后重新构建 | 37 / 11 | 63 | 1986334041 |

- 越界和过期测试中，两个源资产、目录、索引、玩家及 4 个对象的摘要与修改时间均未变。目录漏项时 build 报 `combat/oni-impact missing entry`。移动后用旧路径执行 `be agent batch`，第一项返回 skipped，第二项报告缺失文件。
- 重试后再次导入 copied=0、reused=2、changed=false。清空内容目录后正常 build 的索引与增量导入一致，SHA-256 为 `13971e444be7ff0d65d338c7d5f701ecf39111003b462d14b3097de9122717c6`。同一原生玩家的 480 tick 回放 hash=28441775、trace=1367817846。
- 未测 Windows、Linux、写盘中断和并发写入。严格所有权检查见 [Ownership.md](Ownership.md)。

## 单文件编辑与迁移

从仓库根目录进入项目。先按 [README](README.md) 准备锁定的 GUI 缓存。下列编辑命令会改写当前项目的资产和目录，建议在测试副本运行。

```powershell
Push-Location ./examples/ChronoArena
try {
    pwsh -NoProfile -File ./run.ps1 -Mode enemy-probe
    $edit = pwsh -NoProfile -File ../../tools/be.ps1 agent data set-int assets/Enemies/Oni.asset damage 37 assets/combat.catalog.json | ConvertFrom-Json
    if (!$edit.ok) { throw $edit.error }
    pwsh -NoProfile -File ./run.ps1 -Mode enemy-probe
    pwsh -NoProfile -File ../../tools/asset-guid.ps1 -Action rename -Project . -Source assets/Enemies/Oni.asset -Target Kosei.asset
    pwsh -NoProfile -File ../../tools/asset-guid.ps1 -Action move -Project . -Source assets/Enemies/Kosei.asset -Target assets/Balance/Kosei.asset
    pwsh -NoProfile -File ../../tools/asset-guid.ps1 -Action resolve -Project . -Source 37fe15d2c9aa4908a4f64907d63180de
    pwsh -NoProfile -File ./run.ps1 -Mode enemy-probe
} finally { Pop-Location }
```

要恢复示例，在项目目录用 `-Action move -Project . -Source assets/Balance/Kosei.asset -Target assets/Enemies/Oni.asset` 移回原处，再把上面的编辑值改成 20 执行一次。编辑命令校验字段类型和原摘要。玩家读取时另校验 EnemyStats 范围。

## 内容边界

`run.ps1` 的 build、play、probe、enemy-probe 调用现有 `tools/asset-library.ps1 -Action import`，把 combat 组导入本地原生构建目录。入口从 `build/bin` 启动。运行时只读取 WAL1 的 `assets/libraries/chrono-arena/combat.tsv` 和对应 .asset 对象。每个对象限 4096 字节，超限在文本解码前被拒绝。随后校验 UTF-8、SHA-256、GUID、类型、版本及字段。修改后重新运行导入，R 重置沿用本次加载值。历史回放和三敌人基准使用原来的固定配置。

enemy-probe 与 play 共用加载、战斗步进、渲染和呈现。前者固定每帧两步，玩家静止，在第一次受击后检查血量与命中停顿并退出。没有注入伤害。

M4 无窗口回归在独立目录放入 4097 字节的对象，确认读取上限先于 UTF-8 解码生效。[回归用例](tests/EnemyAssetRead.test.wang)在 VM 与 native 均通过。正常导入的四对象组在 VM 与原生 AOT 预览输出一致，仍读取伤害 20、停顿 7、闪避缓冲 20。其他宿主与运行窗口未验。

## 历史单资产证据

macOS Apple M4，OpenGL 1280×720，锁定 wang-gui v0.3.3。本地临时项目副本复用原编译器与 GUI 缓存。

| 操作 | 第 154 tick 生命 | 状态哈希 |
| --- | ---: | ---: |
| 默认 20 | 80 | 1580717157 |
| CLI 改为 37 | 63 | 450705853 |
| 改名并移动，空内容目录重新导入 | 63 | 450705853 |
| 移出源资产和侧车，直接运行已构建玩家 | 63 | 450705853 |

- 改名与移动后目录字节不变。修改后对象 SHA-256 为 `064b32c2fad38464b33f6262d5c9a468a9cc55209d27f087790e99bdebd7d70a`。
- 原目录摘要过期时 CLI 返回 `ok=false`，未改写源文件。移出源资产与侧车后导入报告 `Unknown asset GUID`，旧索引未变。移出已导入对象后，玩家开窗前报告 `combat/oni missing or unreadable object` 和对象路径，退出码 1。
- 移走 combat.tsv 后直接运行无参数玩家，开窗前报告 `combat/oni missing or unreadable WAL1 index` 和索引路径，退出码 1。
- `-Mode replay` 原生 480 tick 的 hash 为 28441775，trace 为 1367817846。`-Mode pad-replay` VM 与 native 各 6 项通过。
- 首次接入时玩家有 14 条 E_BORROW_ESCAPE。拆出 YAML 编解码后玩家回到 12 条，数据库单独检查仍有 2 条。见 [严格检查与资源复用对照](Ownership.md)。
- 未验证 Windows、Linux、实体手柄、文件写入中断或应用发行包。
