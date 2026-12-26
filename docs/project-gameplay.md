# 用 Wang 项目构建 3D GPU 游戏

> 0.4.2 的新 gameplay 工程采用 [Session 帧接口 v2](frame-api.md)。Android 当前由离线 WebView 执行该 Wang gameplay，详见 [Android WebView Player](android-webview-player.md)。请先按该文档验证 Wasm ABI v2；下文原生 Android GLES 记录和旧版 WValue 导出流程不描述当前 Android Player 入口。

3D 模板新增 **GPU 实战** 预设。主角和目标由项目里的 Wang 程序驱动，关卡、模型、色板和音频由同一个项目的资源图驱动。Windows 使用原生 Player；Android 和 Web 使用 Wang Wasm gameplay 与 BlackEngine Web renderer，Android 将 Web 包离线装入 WebView APK。

可选：[将 Framework233 源码随游戏打包](project-framework.md)。普通模板不需要业务库；项目内的 fw 副本可修改、升级并重新打包。Windows **Code Live** 和 Web 本地开发预览支持[兼容的框架方法热替换](native-gameplay-reload.md)。

## 创建与运行

先按[工程准备](projects.md)准备一级子模块和 SVG 工具。本机需要含嵌套字段修复的 Wang CLI。Hub → 新建项目 → 3D → GPU 实战 → 创建并打开。也可在引擎根目录用 pwsh 7.5+：

```powershell
$env:WANG_EXE = (Resolve-Path ../wang/target/release/wang.exe).Path
$p = Join-Path (Split-Path $pwd.Path) '星岛 3D'
pwsh -NoProfile -File tools/templates.ps1 -Action Create -Id demo3d -ScenePreset gameplay -Project $p
pwsh -NoProfile -File tools/templates.ps1 -Action Check -Project $p
pwsh -NoProfile -File tools/templates.ps1 -Action Test -Project $p
pwsh -NoProfile -File tools/templates.ps1 -Action Play -Project $p
pwsh -NoProfile -File tools/live-graph.ps1 -Project $p -Launch
```

仅对可信工程使用编译、测试、运行和 Live。创建时目标路径不可存在。Hub 打开项目不执行项目代码。Windows 上 F5 或 Play 会构建和验证，Play 启动原生游戏。多次试玩可直接打开项目的 `build/Play Game.lnk`。键鼠：WASD 或方向键移动，空格拾取，Q/E 转动镜头，R 重开。安卓左半屏拖动、右侧点按拾取。第一颗目标在出生点右侧，移动到最右边也能拾取。旧 Replay 是独立软件回放，不是 GPU 运行帧。

**Live** 启动时将工程编译到新会话，随后只重载资料。没有指定工程或显式玩家的图、场景预览会独立编译纯引擎玩家，不运行上一次打包的游戏。Live 的 `LivePlayer.exe` 不执行 MSI 安装、不会替换发行产物，不能作为发布验收。每个会话有自己的临时签名、公钥和缓存。保存 GLB、场景、贴图、音效或图后，按依赖重新烘焙，签名通过才交换，逻辑状态不随同一进程的资源交换重建。离线重启可恢复有效的签名资源，**不等于游戏存档**。[速度与配色](live-game-settings.md)可随同一批资源热更；普通 Live 更改代码需重启，另有[可信开发会话](native-gameplay-reload.md)可以在当前局替换兼容玩法；设计尺寸需重建；不接收远程执行代码。

## 最小编辑路径

- 先读工程的 `blackengine.project.json` 和 `game.settings.json`。有 `gameplay` 声明但入口不存在时拒绝 Build 和 Play，不回退到软件游戏。
- 玩法：`src/Demo3d.wang` 的 initial_state 和 step 决定目标位置、移动和拾取。当前原始玩法使用浮点和 1/60 秒步长，不保证不同架构逐位锁步。改目标时同步改依赖起点和得分的模板测试。
- 数据与代码的连接：`src/gameplay.wang` 的 start 和 frame。slot 1 控制主角，2–4 控制三颗水晶。项目每次创建独立状态和复用的 68 个浮点数。Wang 中返回的不是图像。GPU 每帧更新相机、姿态等少量常量；不逐帧传输静态网格。原游戏的 step 仍会复制小型状态，不声称零分配。
- 外观：用下列命令定位节点。单独修改颜色、局部变换或 actor 绑定，无需重写模型。Inspector 显示的静态分槽布局不写回源文件，也不是实机位置。位移来自 Wang 时不要重复烘入坐标。actor 0 指静态，1–16 指角色槽；协议见[接口表 §4.55](interface-lock.md)。
- `game.settings.json` 速度 1–4，每逻辑步长不变；调色板 0 取默认组，1 取 night，命令行 AssetGroup 优先。项目图标 `assets/icon.svg`。默认 1920×1080，可指定 `-Portrait` 或覆盖尺寸，实际绘制随设备像素尺寸变化。

```powershell
pwsh -NoProfile -File tools/read-scene.ps1 "$p/assets/main.scene" -InspectActors
pwsh -NoProfile -File tools/read-graph.ps1 "$p/assets/game.graph.json" -Impact arena
```

## 打包

```powershell
pwsh -NoProfile -File tools/player.ps1 windows -Project $p -VerifyInstall
pwsh -NoProfile -File tools/player.ps1 android -Project $p -VerifyInstall
pwsh -NoProfile -File tools/player.ps1 ios -Project $p
pwsh -NoProfile -File tools/player.ps1 web -Project $p
```

- `-Project` 和 `-Scene/-Graph/-Texture/-Audio` 互斥。单传 `-Graph` 只有资源，不包含工程逻辑。应用 ID 和版本来自 [player.settings.json](project-identity.md)。分发目录和热更缓存按游戏隔离。正式签名与线上更新源仍需发布前配置。上面四条不会配置公网更新源。资源更新参见 [BE4](bundles.md)。
- Windows 原生走 Wang → C++17 临时翻译单元 → MSVC，默认 WGL、可选 [D3D12](windows-graphics.md)。Android 使用离线 WebView APK；Web 浏览器通过 WebGPU / WebGL2 运行 Wang Wasm gameplay。iOS 导出 XcodeGen + Metal 源包，**未**在 macOS 编译、签名或真机运行。
- 2D 的 gameplay 预设见[精灵批处理](sprite-gameplay.md)。标准 2D/3D 模板、models 预设保留原有[桌面玩法](demo-player.md)。不支持任意 Wang 工程无适配导出、任意运行时换代码或完整 glTF/PBR。

## 复验记录 · Windows x64，2026-12-12

```powershell
pwsh -NoProfile -File tools/test-gameplay.ps1 -Installed -InstalledProject $p
pwsh -NoProfile -File tools/test-apple-bridge.ps1 -Game
pwsh -NoProfile -File tools/android/verify-mumu-game.ps1 -Project $p
$id = (& ./tools/player-identity.ps1 -Project $p).applicationId
node web/verify-browser.mjs "dist/projects/$id/web" build/web/game $p
```

第一条要求上述四份未改动的 GPU 实战工程产物和已安装 Windows 玩家。下表记录引入独立 ID 前的验证；新安装包见[双游戏报告](project-identity.md)。其余平台的触摸、坏包、签名数据与重启验证使用各自开发夹具，不代表发行服务测试。

| 检查 | 结果和本机证据 |
|---|---|
| 真实项目 | 解释器和 native 各 12/12，额外 25 个反例。主场景 21,678 个三角形，其中角色 11,024；夜景 24,750。分发和安装版 EXE、APK、iOS 源包与 Web 五份 BE2 同为 2,861,580 字节、SHA-256 `42C205ACB186228725AB184E451B988F54690A0987DB3A5184EB2AFA663C8E09`，BTX2 与 BAK1 也逐项核对。见 build/game-project-final.log。 |
| [Windows](windows-player.md) | MSI `6076446D2D225792575F9911A397339B038835A0EC412D44A0E9749E336EFE6F`。安装后 WGL 55 次读回，向右 24 步 x=1.92，拾取 1 分，和同姿势未拾取帧差 2,254 像素；夜景位姿、分数、隐藏标记不变，14 次坏包拒绝。build/windows/gameplay/installed/game.json。 |
| [MuMu](android-player.md) | APK `EFF9D734D72EDC6E80A1A14B019607517DD040E181DA7CA40B37F6FF2C239F96`，设备文件匹配。Android 15 x86_64 实装；隔离包实际滑动、拾取、切夜景、拒绝坏代及断网重启通过。改源码重编竖屏后可在起点拾取。build/android-validation/report.json 和 build/android-game/live.log。 |
| [Edge](webgpu-web-validation.md) | WebGPU 实际读回，目标区金色像素 4453 → 277。键盘、触控仿真、竖屏及 BE4 替换通过。项目源码修改后重编，同一输入不再得分。build/web/game/game.json。 |
| Apple | Windows MSVC 执行导出 C 接口，两个实例，1,000 轮共 34,000 tick，另测 BE2 行为 100,000 tick。不是 Swift / Metal 编译或 iOS 运行。build/game-abi.log。 |
| Editor | 同级 Editor 的 build/gameplay-final.log，Play 与 Live 实际检窗；修改面罩色后同一 PID 57404，v1 → v2 复用 12 块、传输 2 块。UI 测试采样工作集约 420 MiB，非长期稳定性证明。 |
