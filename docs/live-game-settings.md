# 运行中调整游戏倍率和配色

适用：2D / 3D **GPU 实战**工程。启动一次 Live，可以连续改倍率、切换日夜、撤销，游戏不重新创建角色或清空得分。桌面编辑器需要匹配本版引擎。单独启动的 Play 没有文件监听器。

## 编辑器操作

1. 打开已保存的可信工程，点 **游戏热更 Live**。游戏在独立原生窗口里运行。Game 页中的图仍是示意或回放，不是游戏的实时帧。
2. 在 **Game → Inspector → 模拟** 改倍率（整数 1–4）或配色（0 为图默认组，1 为 night），Enter 应用到草稿，Ctrl+S 保存。想同时生效就编辑完两个字段再保存一次。
3. Game 页顶部的 **Live 已发布 vN / 倍率 / 组** 来自本地验签并提交后的输出，不从草稿推测，也不是显卡确认。控制台可看下载块数。编辑错误时保留上次提交；改正后再保存。撤销操作后也要保存，生成更高版本。

## Agent 操作

仅需看一行摘要和一个小文件。pwsh 7.5+，在引擎目录执行。示例的 $project 指向自己的工程，不要直接改官方模板或用于已安装对账的工程。

```powershell
pwsh -NoProfile -File tools/templates.ps1 -Action Info -Project $project
# 在另一终端保持运行，或在 Editor 中启动 Live
pwsh -NoProfile -File tools/live-graph.ps1 -Project $project -Launch
```

```powershell
$editor = (Resolve-Path ../BlackEngine-Editor/dist/BlackEngine-Editor.exe).Path
$game = & $editor --project $project --inspect game | ConvertFrom-Json
if ($LASTEXITCODE) { throw 'Inspect failed' }
& $editor --project $project --patch game --expect $game.revision --speed 3 --palette 1
if ($LASTEXITCODE) { throw 'Check the error and read the current revision; do not force overwrite' }
```

Editor 只替换指定字段，过期 revision 拒绝写入（退出 3）。Info 的 speed、palette、group 和 assets 反映磁盘，不代表运行中已接受。Live 输出例：`committed=2 elapsedMs=311 speed=4 group=main`。elapsedMs 只计本次签发与本地组装，未计等待文件事件、显示刷新或公网耗时。

## 分发与兼容边界

- [项目签发与迁移](project-signed-updates.md)：`publish-bundle.ps1 -Project` 在没有粒子文件时使用 BPK3；有显式粒子配置（含停用）时改用 [BPK4](live-particle-settings.md)，日志追加 `particles` 和 `canvas`。仅改倍率、配色不会重置原发射器。先更新玩家再切换发布目录，旧读者不接受新格式。仅有二进制更新不等于配置了远程服务。
- 默认组随发布项目的配色选择。打包时的隐式配色只决定内置资源，不固定后续远程选择。显式 -AssetGroup 优先于发布的默认组，但不能屏蔽倍率改变。选择器属于缓存身份，不要让不同选择器共用同一 Windows 缓存。
- 倍率属于签名目录而非资源块。只改倍率会有新根和目录，缓存完好时不用下载资源块。目录错误、缺块或错误签名不会单独设置倍率。BPK1、BPK2 没有倍率，接受这种目录会恢复编译值。回滚使用更高版本重新签发。
- 自定义 GPU 实战工程需要 gameplay.Session.speed: int64，start 使用编译倍率初始化、frame 用该字段决定每个 1/60 秒 tick 的模拟步数。两个官方工程已含此字段。零步查询不会推进模拟。切换只改当前会话的字段，不改变输入位、角色槽、积分和升级暂停。普通 Live 修改源码需重新启动；另见[可信工程的玩法代码热更](native-gameplay-reload.md)。修改窗口标题、设计尺寸、应用身份仍需重新构建或开新会话。离线冷启恢复资源和倍率，不恢复上一局进度。不下载执行新代码。

## 本机证据 · 2026-12-12

| 验证 | 观察结果 |
|---|---|
| 根工具 | `pwsh -NoProfile -File tools/test-live-game-settings.ps1 -AppleExport`：18 项拒绝，签名非法头、缺块、旧目录恢复、显式选择与 Live 修正。build/tuning-tests.log。另 test-project-signatures.ps1 的 95 个拒绝场景通过。 |
| Windows | [安装验证](windows-player.md)：Garden / Islands 两个 MSI 同版本重装，60 / 75 组 GPU 回读；另 21 次隔离和 Live 回读。速度独改复用 8 块，日夜切换保留输入；3D 位移实测 0.08 → 0.32。build/windows/projects/settings-live.log。 |
| Android | [MuMu 证据](android-player.md)：开发源包同进程 1×、3×、4×，离线 4×，再发 BPK2 恢复编译 2×。build/android-bpk3/rates.json。两款普通 APK 重新安装并独立冷启。 |
| Web | [Edge WebGPU](webgpu-web-validation.md)：2D 步数 1、3、4；3D 采集后位移 0.08、0.24、0.32，得分和隐藏状态保留。build/web/identity-81b2804c998e4a8f946f079ee558eb87/tune.log。 |
| Editor | 2D PID 77676 发布到 v6；3D PID 40000 发布到 v5。每个会话内原生游戏窗口 PID 不变。字段编辑、保存、回退原文、窗口截图和零块变速见 build/tuning-editor-1.log、build/tuning-editor-2.log。 |
| iOS | UI 停表等本地目录恢复，不等网络。源包、默认/固定配色、Swift 文件一致性和导出 Wang C ABI 在 Windows 上验证；未编译 Swift/Metal 或签署、安装 IPA。 |

双项目实际交付摘要：build/tuning-check-garden-v2.json、build/tuning-check-islands.json。未验证 Android ARM64 实机、正式签名、生产 CDN 或长时间设备功耗。
