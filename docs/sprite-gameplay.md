# 2D 生存竞技场 · GPU 实战

> 0.4.2 起，`frame` 与 `sprites` 更新 `Session.info` 和 `Session.batch`，调用后从实例读取。新模板用[帧接口 v2](frame-api.md)。下文依赖列表返回值的旧导出示例只适用于原接口。

![Windows 安装包同源的 WGL 画面](../templates/previews/sprites.png)

在 Hub 选 **2D → GPU 实战 → 创建并打开**，在 Editor 按 Play。标准预设和 Replay 仍为独立的[软件示例](demo-player.md)，不是本页的 GPU 模式。工程是从指定 gitlink 版本导出的独立副本；不修改 Demo2D，不引入反向子模块。准备工作见[项目说明](projects.md)。

## 受击反馈

新建 GPU 实战工程时，模板只在新副本上增加受击状态。实际扣血触发 6 个模拟 tick：前两帧全白，随后 80%、60%、40%、20%。存活者恢复原色，已击杀对象立即退出碰撞与目标选择，仅保留最多 96 个独立残影。连续命中刷新计时，暂停不推进。不会因靠近、挥空或其他单位掉血而闪白。

日、夜图集 80–82 是 5–7 的同形白色剪影，83 与 84 是飘字正负号。替换图集时保留这些格；修改怪物外形时同步更新遮罩。运行 `pwsh -NoProfile -File tools/test-hit-flash.ps1` 检查真实 WGL 像素。旧工程没有这些状态，不能只换图集；不要复用旧状态快照。飘字工程见 [BattleNumberHelper](damage-game.md#battlenumberhelper)。

## 从命令行创建和打包

在引擎根目录使用 pwsh 7.5+，新建时目标目录必须不存在。只编译和启动可信工程。

```powershell
$env:WANG_EXE = (Resolve-Path ../wang/target/release/wang.exe).Path
$p = 'build/game2d'
pwsh -NoProfile -File tools/templates.ps1 -Action Create -Id demo2d -ScenePreset gameplay -Project $p
pwsh -NoProfile -File tools/templates.ps1 -Action Verify -Project $p
& "$p/build/player/Game.exe"
pwsh -NoProfile -File tools/live-graph.ps1 -Project $p -Launch
```

以下为**独立**操作。应用 ID 和版本来自 [player.settings.json](project-identity.md)。不同 ID 的游戏可在本机并存，默认分别写到 dist/projects/<applicationId>/<target>/。不要对游戏使用只导出场景数据的 -Graph。

```powershell
pwsh -NoProfile -File tools/player.ps1 windows -Project $p -VerifyInstall
pwsh -NoProfile -File tools/player.ps1 android -Project $p -VerifyInstall
pwsh -NoProfile -File tools/player.ps1 web -Project $p
pwsh -NoProfile -File tools/player.ps1 ios -Project $p
```

- WASD、方向键或拖动移动。自动攻击，捡取经验宝石。升级时按 1/2/3 或点左、中、右三栏；R 或右上图标从头开始。
- 默认 1920×1080 横屏，打包可加 -Portrait 或 -Device。世界短轴 90 单位，长轴随画幅。绘制直接对应窗口像素；图块为有意的 32 像素像素画，不是放大 160×90 离屏帧。
- Windows 走 WGL、Android 走 GLES；原生 Wang AOT，不依赖 WebView 或 Wasm。只有 HTML/WebGPU 用浏览器 Wasm 运行同一套游戏逻辑。iOS 输出 XcodeGen 源工程，**未在 Apple 设备上编译运行**。

## 最短修改路径

| 目标 | 工程内文件与边界 |
|---|---|
| 玩法 | src/main.wang 的 NewState、Step、ChooseUpgrade。升级选项是 1 环绕、2 多发、3 吸血、4 提高攻击频率、5 提高生命与护盾上限、6 补满。 |
| 镜头、角色、HUD | src/gameplay.wang：frame 将输入交给固定步模拟；sprites 读取状态并按顺序写实例。每帧复用同一列表，下一次调用前读取。普通 Live 改 Wang 源码需重启；可信工程可用[代码热更](native-gameplay-reload.md)。 |
| 图集 | assets/sprites.png 是 main，assets/sprites-night.png 是 night。仅接受 512×512 RGBA8 单层 BTX1。编号按行从 0 开始：0 白、1 圆、2 面板、3–4 主角、5–7 敌人、8–10 掉落、11 弹、12 环绕、13–15 HUD、16–28 地形和点缀、32–68 数字字母与冒号。引擎的 tools/icons/sprites.mjs 为原始图块绘制源码。 |
| 热更 | assets/game.graph.json 的 day/dusk 指向两张图，common 共享音效和工具场景。Live 下改当前图集，或改当前纹理引用并保存。BE2 保留给工具链校验，2D 画面不消费其几何和颜色。游戏中可用 [speed 和 palette](live-game-settings.md) 调整倍率与图集，palette=1 选择 night。 |
| 图标 | assets/icon.svg，打包阶段自动生成平台图标。 |

定位图集影响及重建原始日夜 PNG 到空目录，不改项目文件：

```powershell
pwsh -NoProfile -File tools/read-graph.ps1 -Graph "$p/assets/game.graph.json" -Impact dusk
$atlas = New-Item -ItemType Directory -Path "build/atlas-$([guid]::NewGuid())"
node tools/icons/sprites.mjs $atlas.FullName
```

签名更新按[精灵接口](interface-lock.md#456-项目游戏--gpu-精灵)校验，再换 GPU 资源；游戏会话不重建。离线恢复资源不代表恢复存档。默认包不会自行连接开发服务，测试使用本地签名源或独立验证构建。Windows 发行副本更新器已默认开启尺寸预检；仓库通用更新器用于此工程时需显式传 -Sprites。详细说明见 [Windows](windows-player.md)、[Android](android-player.md)、[Web](webgpu-web-validation.md)。

## 复验（Windows x64，2026-12-12）

```powershell
pwsh -NoProfile -File tools/test-sprites.ps1 -Installed -InstalledProject $p
pwsh -NoProfile -File tools/test-apple-bridge.ps1 -Sprites
pwsh -NoProfile -File tools/test-apple-bridge.ps1 -InvalidSprites
pwsh -NoProfile -File tools/android/verify-mumu-sprites.ps1 -Project build/game2d
```

以下为引入独立 ID 前的测试。新包见[双游戏并存](project-identity.md)。

- 模板解释器和 native 各 8/8。两张图集可复现，增量重新导入没有重烘焙无关节点。分发与安装 EXE、APK、iOS 源包、Web 的图集逐一比对，1,048,588 字节 SHA-256 为 `8AAFD786C99C3F8465662D3F411BDF38ADAB9DB96944CA69A77585B90E237783`，BE2 和音频也分别一致。见 build/spr-full-final.log。
- Windows RTX 5070 Ti：MSI 安装前后各 40 组回读。更新器签名预检拒绝 4 次，播放器独立拒绝 4 次。见 build/spr-install-final.log 与 build/windows/installed/game.json。
- MuMu Android 15 x86_64：实装，2560×1440，首帧 117 个实例，单次绘制。隔离验证包触控、静置至 2057 步、23 杀 288 分，选卡暂停中替换夜间图集，复用 7 块、下载 1 块，保留分数和选项。中间卡提升至 10 HP。无效尺寸与多层包均拒绝，断源重开恢复夜版。见 build/android-sprites-validation/report.json、build/android-sprites/live.log。未验 ARM64 真机和发行签名。
- Edge WebGPU：键盘上移至第 591 步触发升级。日夜替换前后状态和实例一致，GPU 读回改变，坏包拒绝，重开离线恢复。见 build/web/sprites/sprites.json。
- Editor 点查日夜格、Play、Live 实测。Live 修改图引用，进程 63012 不变，v1 → v2 只传 1 块。Hub 的 2D/3D 各预设交接记录见同级 Hub 的 build/smoke-8fe0708e9f。
- iOS：仅在 Windows 用 MSVC 执行导出的 C 接口。横竖交替 2057 步，峰值 190 个实例；另将 9 类异常批次注入一次性项目，接口拒绝且调用方缓冲不变。见 build/spr-abi.log、build/spr-neg.log。未验证 Swift/Metal、真机、签名和商店发布。
- 这是可运行的模板，不是长期负载证明。批次上限 1024；模板预留 HUD 空间、先裁掉屏外掉落物，过量掉落、子弹或环绕物可能不全部显示。原示例的模拟仍有每步复制及掉落列表增长，未做长时间内存上界验证。
