# 决斗菜单与玩家设置

在仓根启动。默认玩家和 `-Rigged`、`-Counter` 共用[启动菜单](src/FrontMenu.wang)。首次进入默认关闭黑白闪，可点击 Off、50% 或 100%，也可按 F 循环。开启会产生快速明暗变化。

```powershell
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode play -Counter
```

- 按 Enter 或点击 Begin duel 开战。战斗中按 F 同样会保存选择。
- 战斗中按 Esc 暂停并回到菜单。在菜单改档后，按 Enter 或点击 Resume 继续。再按 Esc 退出菜单所在的玩家进程。
- 打开菜单时清除窗口积压的输入和可见闪光。菜单不推进模拟，不清空已经进入战斗状态的取消请求。恢复时重新建立按键基线，菜单停留时间不补进战斗。

## 本地可玩目录

本次保留 `examples/ChronoArena/build/playable-4ff4c563f2b5`。使用普通 `src/main.wang` 原生构建与前次[独立候选](Candidate.md)四个原始数据文件，五个文件中没有个人设置。已核对背景、战斗索引和两个对象的 SHA-256。可执行文件摘要为 `4ff4c563f2b5ebb7b6564f04bd610921c75600cbcf30d0c8b958f5741ce9959e`。直接运行该文件的首次受击检查，在第 154 tick 剩余 80 HP，停顿 7 tick，未写入玩家设置。前次候选保留原样。

在仓根启动这份本地玩家。去掉 `--counter` 可改用基础动作。

```powershell
. ./scripts/guard.ps1
$localPlayer = (Resolve-Path ./examples/ChronoArena/build/playable-4ff4c563f2b5).Path
Push-Location $localPlayer
try {
    Invoke-BeProcess "$localPlayer/chrono-arena" @('--counter') 600
} finally { Pop-Location }
```

## 保存位置

[玩家设置](src/PlayerSettings.wang)使用 Wang 文件根下的 `ChronoArena.settings`。普通开发入口位于 `examples/ChronoArena/build/bin/ChronoArena.settings`。直接运行独立玩家时，先切换到该玩家目录。每份本地目录单独保存，手动清理目录也会删除选择。构建只更新可执行文件及导入的资源，不分发个人设置。

文件采用 UTF-8 和 LF，首行是 `ChronoArena/1`，第二行是 `flash=0`、`flash=50` 或 `flash=100`，以换行结尾。载入不写文件。缺失时默认关闭，损坏或未知版本时关闭并提示。明确修改后原子写入，若失败，菜单显示 Save failed 和 Session only。回放、探针与计时入口不加载玩家设置。

## 原生验证

从仓根使用已核验的 GUI 缓存。命令在受管目录内启动三个独立菜单进程，再用普通玩家单独检查回放。测试窗口需保持前台，期间不要操作按键。窗口读回图保存在 `examples/ChronoArena/build/menu-loaded.png`。若调用方已指定 `WANG_SANDBOX`，探针会拒绝启动。已用临时根确认该路径不写入配置。

```powershell
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode menu-proof
```

2026-12-22，macOS Apple M4，1280×720，GUI v0.4.0。接入全身 GLB 后，普通玩家 84 个模块、[测试入口](tests/MenuProbe.wang) 87 个模块均通过严格检查和原生构建。测试入口通过 AppKit 在自己的窗口中排入键鼠事件，直接调用普通玩家的 [Open 和 Run](src/main.wang)。首次提交战斗画面后才开始累计实时时间。复验缺失与已保存档位均从战斗中返回并从同一步继续，结束时均为第 7 步。损坏档位保持关闭。以下表格保留此前的具体时序样本。

| 启动状态 | 实测动作 | 结果 |
|---|---|---|
| 文件缺失 | 连续两个 F 按下事件，Enter 开战，J 斩击，Esc 返回，继续再返回 | 只保存一次 50%。第 9 tick 暂停，攻击余 16 步，从第 9 tick 继续到第 11 tick |
| 重启读取 50% | 按下与松开落在不同档位，随后点击关闭和 50%，鼠标开战 | 跨档释放未写入。仅保存 0 和 50。第 8 tick 暂停，攻击余 17 步，从第 8 tick 继续到第 12 tick |
| 损坏值 | 载入 `flash=bad` 后退出 | 菜单选中关闭，模拟 0 tick，原文件 SHA-256 未变化 |

以上停下的 tick 取决于原生帧间隔，验收只要求攻击中返回、从相同 tick 恢复并继续推进。重启时 HD 菜单 CRC32 为 2918231417。两次短实战均未发生伤害，未用此测试评价闪光亮度或光敏合规。

保持已保存的 50% 重新构建普通玩家，运行 `--counter-replay`。240 帧、480 tick、两次命中、一次取消、21 个冻结 tick。主哈希 28441775、轨迹 1367817846，零丢步。设置文件哈希不变。该回放仍断言闪避接上挑、命中停顿、关闪和零脉冲。

[配置测试](tests/PlayerSettings.test.wang)在 VM 和 native 各通过 4 项，覆盖三档、重复字段、截断、非法 UTF-8、未知版本、超长记录、写入冲突及焦点恢复时按住 Return 的重复事件。恢复时先记录主键盘与小键盘 Enter 的按下状态，放行操作后仍需松开再按。以绝对源路径在独立临时目录内验证。

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
$test = (Resolve-Path ./examples/ChronoArena/tests/PlayerSettings.test.wang).Path
$lease = New-BeRunCache
$previousHome = $env:WANG_HOME
$env:WANG_HOME = (Resolve-Path ./examples/ChronoArena/build/wang-home).Path
Push-Location $lease.FullName
try {
    $argsList = @('test',$test,'--strict','-j','1')
    Invoke-BeProcess $w $argsList 60
    Invoke-BeProcess $w ($argsList + '--native') 80
} finally {
    Pop-Location
    $env:WANG_HOME = $previousHome
    Close-BeRunCache $lease
}
```

未测实体键鼠、手柄、持续 120 Hz、掉电恢复、并发写入及其他平台。
