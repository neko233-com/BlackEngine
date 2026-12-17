# 不关窗口修改 Wang 玩法

Android 另有[离线 A/B 预览](android-code-preview.md)，手动切换 APK 中已编译的两个版本，不支持运行中添加第三版代码。

仅供**已审查的本地开发工程**。命令行普通 Play 在启动时编译工程；普通 Live 后续只交换资源和设置。Editor 单人 Play 可在确认信任后同时监听代码和资源。安装包、线上签名更新和本机代码预览是三条不同路径。不要向用户分发开发预览目录。

## Windows x64

在同级 BlackEngine-Editor 中打开官方 GPU 实战模板，保存场景及游戏设置。点击「代码热更」，检查工程后点击右下「信任并启动本次预览」。Esc 取消；停止后下次要重新确认。也可从引擎根目录运行（PowerShell 7.5、Wang release、MSVC x64）：

```powershell
$env:WANG_EXE=(Resolve-Path ../wang/target/release/wang.exe).Path
# 仅在创建新工程时执行第一条，目标目录不能已存在
pwsh -NoProfile -File tools/templates.ps1 -Action Create -Id demo3d -ScenePreset gameplay -Project build/my-islands
pwsh -NoProfile -File tools/live-graph.ps1 -Project build/my-islands -Launch -WatchCode
```

先拾取一个目标，再到 `src/gameplay.wang` 将 `ticks * session.speed` 临时改为 `ticks * session.speed * 2` 并保存。2D 用 demo2d，对应 `ticks * p.speed`。等待控制台 `code-accepted=1`，观察移动速度变快、已拾取目标没有复活。还原公式再保存。新一代只编译玩法模块，不重建渲染窗口。关闭游戏窗口结束监听。只需调参数时建议用普通 Live，见[速度和配色](live-game-settings.md)。

| 控制台 | 含义 |
|---|---|
| code-watch pid=… | 已启动本次预览，不代表第一帧已呈现 |
| code-start=N / code-ready=N | 开始编译 / 候选已写入；还不能判断接管成功 |
| code-accepted=N | 同一玩家已迁移并接管，可以回收旧模块 |
| code-failed=N / code-rejected=N | 构建失败或玩家拒绝；旧局继续。修正并修改文件再次保存；布局变更需重启 |
| committed=N | 独立的签名资源代号，不代表代码已接管 |

监听覆盖 src 下的 .wang 文件和显式安装的框架副本。每 3 秒复核内容摘要以弥补事件丢失。单个编译任务串行发布；前后核对工程、摘要及布局；编译期间修改会放弃过期候选并检查最新内容。重复错误不会按帧重编。等待玩家回执时不覆盖在途代，超时先告警。

### Editor 单人 Play

Windows GPU 玩法工程由 Editor 确认本次信任后调用 `tools/live-graph.ps1 -Project <工程> -Launch -WatchCode -EditorPlay -GraphicsBackend wgl`（也可选 d3d12）。这是给 Editor 调用的隐藏窗口协议；直接从终端预览请用上面的普通命令，**不要**加 `-EditorPlay`。启动日志中的 `editor-play-pid=…` 只表示进程已创建，停靠、显示和正常关闭由 Editor 管理。没有显示窗口时不推进游戏。

预览使用原用户 `%LOCALAPPDATA%\BlackEngine\EditorPlayers\<applicationId>\p1` 存档与独占锁；资源缓存和候选 DLL 留在随机开发会话目录。同一应用不能同时写 P1。持久存档与运行中迁移不同：正常关闭时按**当前已接管的代码**写入源码摘要，只有同一源码的 Play 或普通玩家才能恢复。正在编译、编译失败或被拒绝的修改不会更新这个摘要。读档不兼容时先恢复匹配源码或备份原档，不会静默覆盖；强制终止不保证存档。

无窗口复验（引擎根目录，使用独立新建模板）：

```powershell
pwsh -NoProfile -File tools/windows/test-editor-play.ps1
pwsh -NoProfile -File tools/test-game-snapshot.ps1
```

第一条只检查参数拒绝、WGL 3D 和 D3D12 2D 的私有 EXE、首个候选 DLL、来源指纹和后端；第二条运行独立编解码探针，核对存档与迁移摘要不能互读。它们不启动玩家，不能替代实际停靠、暂停、性能采样、同进程资源与代码更新以及正常关闭后 P1 续玩的联调。

## 修改项目内 Framework233

已有工程先按[项目框架](project-framework.md)安装。也可以用以下命令创建一次性示例。Windows 编辑器中选择 **Code Live** 并确认信任，或从 BlackEngine 根目录执行：

```powershell
$env:WANG_EXE=(Resolve-Path ../wang/target/release/wang.exe).Path
$p="build/controls-$([guid]::NewGuid().ToString('N'))"
pwsh -NoProfile -File tools/new-framework-game.ps1 -Project $p -Template demo3d
pwsh -NoProfile -File tools/live-graph.ps1 -Project $p -Launch -WatchCode -GraphicsBackend d3d12
```

此示例的 D 键向左。只修改该项目的 `vendor/Framework233-BlackEngine/src/input.wang`，将 `InputMaskSwap` 最后的计算改为 `return keys;`。保存，看到 `code-accepted` 后 D 应向右，已获得的分数仍保留。恢复原公式，等待下一次确认。不要去改兄弟仓。

- 用与打包相同的声明、文件上限和链接检查来读取副本。未声明的 vendor 不参与摘要；不读取上游仓。扫描失败（`Source scan failed`）先修复清单或文件，当前局继续。变更版本、类布局、导入或文件集合要重开预览；整包升级前先停止。
- 迁移仅针对纯数据。不要把已打开的套接字、文件句柄、设备或其他外部资源塞进 Session，即使句柄的字段类型是整数。重新连接及外部副作用由项目负责。
- Web 只支持本地手选，先运行 `pwsh -NoProfile -File web/build-reload.ps1 -Project $p -Profile controls -Generation 0`，再运行 `node web/serve-reload.mjs controls`，按提示打开本机地址。另一个终端对同一项目和 profile 构建 `-Generation 1`，在页面选择 `build/web/dev-controls/game-1.bewang`。每次递增代号，重开时用新 profile。

## 能迁移什么

只迁移 Session 根对象可达的兼容数据：有限数字、布尔、字符串、普通数据类、列表及对已完成节点的共享引用。每一代重新初始化模块，不传递全局状态、资源句柄或原生地址。拒绝环、空值、不匹配的类型和无效倍率；上限 4 MiB、65,536 个值、64 层。不是存档或网络协议。模板的 frame 必须能在零步查询时输出完整姿态；2D 还要输出有效精灵批。

文件集合、导入和类声明参与保守的布局检查，修改类字段、增加文件等需要重新启动。扫描器只支持模板使用的 Wang 子集，单文件最多 2 MiB，总共最多 8 MiB、4096 个目录项，禁止链接。Wang 编译器检查语义，接收模块按元数据再次验证状态。同一字段的业务含义改变无法自动识别。

候选在当前进程内执行，SHA-256 用于检测文件不一致，**不是签名、权限隔离或沙箱**。状态校验、错误试帧和编译失败可以保留旧局；原生崩溃、死循环或外部副作用无法自动回滚。只在受信目录使用，密钥、构建机、外部数据不应暴露给不可信工程。

## Web 与移动端

[WebGPU 本地开发页](webgpu-web-validation.md)使用 `web/build-reload.ps1` 建 G0，再手动选择本地 .bewang 候选，保持同一页面与 GPU 管线。不会通过网络拉取代码，普通 Web 发行包不带加载器。没有浏览器自动监听。**Android 和 iOS 未启用此代码通道**；原生分发继续使用预编译代码及签名资源。iOS 仅导出工程和检查 C ABI，未通过 Apple 设备验收。

## 框架副本复验（2026-12-13）

```powershell
pwsh -NoProfile -File tools/test-reload-schema.ps1
pwsh -NoProfile -File tools/windows/test-framework-drift.ps1
foreach ($backend in 'd3d12','wgl') {
    pwsh -NoProfile -File tools/test-code-watch.ps1 -Framework -GraphicsBackend $backend
    foreach ($demo in 'demo2d','demo3d') {
        pwsh -NoProfile -File tools/windows/test-framework-reload.ps1 -Template $demo -GraphicsBackend $backend
    }
}
pwsh -NoProfile -File web/reload-fixtures.ps1 -Framework
# 按上一步的 Run 提示用生成的 wf-... 目录名运行 node web/verify-reload.mjs
```

- 监听：两个后端各验证同一 PID 和窗口的 G1 接管、损坏清单、语法及布局拒编、试帧拒绝和 G5 恢复。另在 MSVC 编译中做等长且同时间戳的替换，旧候选未发布，G3 可继续发布。
- Windows x64：四组游戏/后端组合各检查 16 帧 GPU 读回。按住 D 更新 `fw.InputPlayer` 的蓄力逻辑，保留按下时长及当前局，逐帧与等效输入参考比对。不是 64 个独立功能。
- Edge 硬件 WebGPU：两个游戏均在原页面完成反向、恢复和失败拒绝。首次同步迁移 2D 25.6 ms、3D 14.4 ms；这是单次观测，不能承诺全程 60 Hz。测试用例在 `build/web/wf-9873dfb859`。不代表移动浏览器或线上代码分发。

## 普通模板复验与边界（2026-12-12）

```powershell
pwsh -NoProfile -File tools/test-reload-schema.ps1
pwsh -NoProfile -File tools/test-game-snapshot.ps1 -Web
pwsh -NoProfile -File tools/test-code-watch.ps1
pwsh -NoProfile -File tools/windows/test-game-reload.ps1 -Project build/garden-v2
pwsh -NoProfile -File tools/windows/test-game-reload.ps1 -Project build/islands
```

- 两模板 36 次拒绝通过。MSVC 与 Emscripten/Node 各完成 2D、3D 24 tick 连续性验证，每个工具链拒绝 164 + 171 个异常状态。见 build/game-snapshot/23e096b3dcc74f178ed1dcb90c7d2174。未测试跨设备存档互读。
- 实际监听 build/hot-watch3.log：PID 103192、HWND 64425390，G1 接管、编译同时独立发布倍率 2；语法错误、字段变更、空试帧依次失败，G5 恢复、旧 DLL 回收并关闭。Editor 另验证两模板，见相邻仓 build/fix-code2.log、fix-code3.log。
- [Windows GPU](windows-player.md)：2D 24、3D 28 次回读，六次编译 6.019–11.593 秒，四次成功迁移的整帧回读 9–11 ms。不是发布帧率基准。
- Edge 硬件 WebGPU：build/web/ws-c7c8003c7b。2D 同步迁移 21.6–26.3 ms，超过 60 Hz 单帧预算；3D 8.1–11.4 ms。仍需优化，不能称无卡顿。
- 已安装的两款 Windows 玩家和 MuMu Android 15 APK 另做验证，见 build/hot-check-islands.json、build/hot-check-garden-v2.json。没有重新安装，未向安装版注入开发加载器。
