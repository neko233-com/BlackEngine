# BlackEngine 工程、Hub 和纯 Wang Editor

## 从 Git、HTTP 或 Demo 新建

安装版首次启动会在本地创建 Untitled 空白场景。游戏示例在选择时下载。以下命令从引擎根目录运行，目标必须是尚不存在的目录。

```sh
./be template list
./be template init demo2d ../Arena
./be demo init flypet3d ../Flight
./be template init --git https://github.com/neko233-com/BlackEngine-demo-ios.git ../Island
./be template init --http https://codeload.github.com/neko233-com/BlackEngine-demo-ios/zip/073c77ad2f30e313bcc24fac584b811a79b742de ../Coast
```

- `be template init`、`be demo init` 和 `be init template` 使用同一个初始化入口。接受 Git 仓库地址、HTTPS ZIP 地址（本机回环地址也支持 HTTP）或示例名。ZIP 可用 `--sha256` 指定预期摘要。请优先使用 HTTPS。
- `demo2d`、`demo3d` 和 `hd2d` 创建 BlackEngine 项目。`flypet3d` 和 `demo-ios` 需要对独立 GitHub 仓库的固定版本有读取权限，默认使用 Git，可加 `--http` 获取 ZIP。`reef`、`dungeon`、`pet`、`mario` 和 `field-guide` 生成独立 Wang 工程。
- BlackEngine 项目按目标目录设置新名称和标题，生成新的 `applicationId`，版本从 1.0.0、构建号 1 开始。保留原场景、对象 ID、局部变换、分辨率和资源引用。初始化跳过 Git 元数据、旧构建目录、常见签名密钥和来源项目的智能体指令。下载的代码不会自动执行。
- 需要保留项目身份时，运行 `be demo clone HTTPS_URL NEW_DIRECTORY` 获取浅克隆。预取和离线使用见[桌面发行说明](desktop-distribution.md)。

## 在源码仓库中从本地模板开始

以下命令在 BlackEngine 根目录运行。公开的 BlackEngine 主仓内已包含 2D、3D 模板及资源，Windows 上用 PowerShell 7.7+ 即可离线列出和创建项目。List 和 Create 不调用 Git、Wang、npm 或网络。试玩另需 Wang release CLI、Windows SDK、MSVC x64、Node 22.15+ 以及图标生成器依赖。

```powershell
pwsh -NoProfile -File tools/templates.ps1 -Action List
# 选用未占用的路径
$arena = Join-Path (Split-Path (Get-Location).Path) '我的 2D 游戏'
pwsh -NoProfile -File tools/templates.ps1 -Action Create -Id demo2d -ScenePreset gameplay -Project $arena
# 以下是可选的试玩和桌面工具准备步骤
npm ci --prefix tools/icons --ignore-scripts
pwsh -NoProfile -File ./tools/be.ps1 build-all
pwsh -NoProfile -File ./tools/be.ps1 editor $arena
```

在 Hub 中按 Ctrl+N，选择 2D 生存竞技场或 3D 浮空遗迹，填写已有父目录及新名称，再按 Ctrl+Enter 创建并打开。右上角可切换中英文。不需要 Hub 也能创建，以下命令需选择未占用的路径。打开项目不自动执行源码；只对可信项目执行 Test / Play 等动作。

```powershell
$game = Join-Path (Split-Path (Get-Location).Path) '我的 3D 游戏'
pwsh -NoProfile -File tools/templates.ps1 -Action Create -Id demo3d -ScenePreset gameplay -Project $game
pwsh -NoProfile -File ./tools/be.ps1 editor $game
pwsh -NoProfile -File tools/templates.ps1 -Action Test -Project $game
pwsh -NoProfile -File tools/templates.ps1 -Action Play -Project $game
```

项目内的 `blackengine.project.json` 记录模板、版本和相对入口。游戏的[应用 ID 和发行版本](project-identity.md) 单独保存在 `player.settings.json`。Agent 先读 `AGENTS.md`，用 `tools/templates.ps1 -Action Info -Project <目录>` 获取摘要，检查磁盘修订后再写。Check 检查源码；Replay 在独立临时目录生成三张离线 PNG；Test 先重新生成并校验帧，再跑解释器和 native。Build、Play、Verify 对应编译、启动和验证 [Windows 交互游戏](demo-player.md)。不要把回放图当做实时渲染。

**GPU 实战**：选 2D 或 3D → GPU 实战，或在创建时加 `-ScenePreset gameplay`。Play 和 Live 都会编译项目里的 src/gameplay.wang。[2D 生存竞技场](sprite-gameplay.md) 运行 src/main.wang 并热换图集，[3D 浮空遗迹](project-gameplay.md) 运行 src/Demo3d.wang 并热换关卡。构建不同平台用 `tools/player.ps1 <target> -Project <目录>`。

标准模板：CLI 创建时加 `-ScenePreset models` 可将[静态模型示例](static-models.md)连同依赖复制进工程，省略时仍为行为示例。模板游戏本身不受此参数影响。

**标准模板和 models 预设中区分两条流程**：游戏逻辑在项目 src/，标题、速度、调色板和尺寸在 game.settings.json；assets/game.graph.json 和 assets/main.scene 是独立的 [Player](players.md) 场景，可练习编辑、打包与热更新。场景改色不会重写游戏源码，打包场景不会自动把这两个游戏移植到手机。

## 维护关系

| 项目 | 职责与边界 |
|---|---|
| ../wang | 工具链，指定 WANG_EXE 或从同级仓库定位。核心不引入窗口/GPU。 |
| [wang-gui](https://github.com/neko233-com/wang-gui) | 独立 Wang 库。编辑器通过 [Git 标签](../editor/wang.toml) 和[锁文件](../editor/wang.lock) 固定版本，首次使用见[工作区指南](unified-editor.md#启动)。控件、命中、虚拟搜索、纹理缓存、窗口、OpenGL 及事件循环均由 Wang 实现。Windows 系统 ABI 通过 Ptr 调用；无自制 DLL、其他语言 GUI 桥或 WebView。 |
| editor 0.1.0 | Wang 原生 AOT + wang-gui。工程、层级、Scene / Game、检查器、控制台和 Agent 协同，按文件 SHA-256 防覆盖。Scene 是几何预览，不是最终材质。嵌入式游戏支持[暂停、继续和单步](player-transport.md)。 |
| ../BlackEngine-Hub 0.1.0 | Wang 原生 AOT + wang-gui。发现模板、创建工程、维护最近列表，通过指定路径打开 Editor，不随游戏分发。旧 WPF 工程仅供迁移参考。 |
| ../Framework233-BlackEngine | 可选的纯 Wang 业务库，提供 Model、Socket、同步、输入、多语言、敏感词等。核心不依赖引擎或 GUI，导入不启动网络。由游戏在 wang.toml 中按需声明。 |
| ../BlackEngine-demo-25D | 独立的 2.5D 灯会游戏，不是 Hub 模板。依赖由示例自己的 `wang.toml` 声明，包括 wang-gui、Framework233 和引擎的 [spine43 包](spine43.md)。Windows 便携 ZIP 包含原生程序与 assets，不要求玩家安装 Editor。 |
| BlackEngine | 编辑器库、资源编译和原生玩家，拥有 templates/catalog.json、预览、模板装配器和 tools/templates.ps1。 |
| templates/sources/ | 官方 2D 和 3D 模板源码副本及逐文件 SHA-256 清单。原始版本标识保留在 catalog.json 与项目记录中。 |

表中以 `../` 开头的目录都是同级独立工程，不是引擎子模块。先读目标工程的 AGENTS.md；Wang 工具链说明位于其仓库文档中，不是运行或构建依赖。不要自动 init、commit、push 或递归更新。

更新模板时，在公开的 BlackEngine 主仓内一并评审 templates/sources/、校验清单、catalog.json、预览、模板适配和 tools/templates.ps1 中的版本及清单摘要。List 将缺失或改动过的源码标为不可用。Create 再次核验并只复制清单列出的字节，不带 .git、旧 build 或额外文件。Demo2D 的 PNG 修正只应用于生成的项目，见 templates/prepare.ps1。可选伤害示例的 -Arcade 另需已审核的 templates/sources/arcade 扩展，缺失时显式报错。

Check、Replay、Test 通过 scripts/guard.ps1 限时启动 Wang。Replay 及模板测试在受管目录中创建临时文件，完成时释放占用并清理。重放的三张 PNG 保留在项目的 build/shots 目录。

统一发行入口是根 scripts/pack.ps1，默认免安装 ZIP，MSI 单独启用。见 [Windows 工具发行](windows-release.md)。项目可选用 [Wang 游戏资源库](asset-library.md)，按组导入素材。

## 可信工程的编辑器工具

打开编辑器顶部的 **Wang 扩展**，点击 **创建注解扩展示例**，在项目 `Editor/` 目录生成 [Extensions.wang](../editor/examples/hot-extensions/Extensions.wang) 和 [EditorApi.wang](../editor/examples/hot-extensions/EditorApi.wang)。默认游戏模板不带项目工具。已有 `Editor/` 时，保留原文件并合并所需声明。完整[工具栏示例](../editor/examples/Editor)还包含 `Commands/Report.wang`，复制后可在扩展面板中选择 **安装或更新 SDK**。

下面的 `Editor/Extensions.wang` 在播放键左侧添加下拉菜单，其中一项打开内置对象查找，另一项直接调用项目函数。

```wang
import "EditorApi.wang" as ui;

@Editor.Toolbar("Review tools","审查工具",id="review",zone="play-before",action="Dropdown")
fn Review(){}

@Editor.Toolbar("Search","查找",id="find",zone="group:review",action="Find")
fn FindObject(){}

@Editor.Toolbar("Review","审查报告",id="report",zone="group:review",tint="gold")
fn Report(r:ui.Request){ui.Status(r.Local("Check camera framing","检查镜头构图"));}
```

在 **code** 中审查源码和依赖，再选择 **信任并启用热重载**。打开工程不会执行项目代码。授权只在本次会话有效，保存代码、选择物体和点击按钮都可能在本机执行回调。保存入口或其导入模块后，编辑器自动更新按钮、检查器、预览器和项目设置。编辑器扩展由 Wang 编译器生成入口，无需编写 `main` 或手动分发命令。

设置 `zone="scene"`、`"game"` 或 `"inspector"`，可以把按钮和分组放在对应视图。`"play-after"` 紧接倍速控件。父项应先于子项声明，支持一层分组。空间不足时在 **工具** 或全局搜索查找。参见[项目工具栏](../editor/docs/toolbar.md)。

静态配置可直接写入 `Editor/toolbar.beui`。其中 `Run` 只执行同 ID 的 `Editor/Commands/<id>.wang`，每次点击需单独授权。审查项目后也可以从引擎目录显式运行独立命令。

```powershell
pwsh -NoProfile -File tools/editor-tool.ps1 -Project $game -Command report
```

需要本机联机测试时另行启动[双人测试房间](test-sync.md)。

## 本机回归

```powershell
# 离线验证两种模板的三种预设、隔离编辑、拒绝覆盖与源码及清单篡改
pwsh -NoProfile -File tools/test-templates.ps1 -CreateOnly
# 另含 Wang 检查、回放、双端测试和玩家验证
pwsh -NoProfile -File tools/test-templates.ps1
pwsh -NoProfile -File tools/test-wang-gui.ps1
pwsh -NoProfile -File ../BlackEngine-Hub/tools/verify-native.ps1
```

2026-12-12 Windows x64：两份中文空格路径新工程均通过 Replay、解释器和原生测试（2D 各 6、3D 各 10）、键盘交互、计分、窗口和图标验证。Hub 新建两项目并分别启动 Wang Editor，按独立窗口标题核对。wang-gui 两套各 3 测试，独立原生示例在 RTX 5070 Ti 实际绘制 1000 项的 8 个可见行及 1 个搜索框，读取 GPU 帧。另用无插件原生 mesh 示例回读像素，确认近处三角形遮住后画的远处面，2D 控件仍能盖在网格前。检查脚本是源码约束和冒烟测试，不是沙箱。

Editor 额外运行 `pwsh -NoProfile -File editor/verify.ps1 -Live`，对 2D、3D 独立副本检查 CLI 修订冲突、窗口输入、设备检索、竖屏、撤销重做、原生 Game.exe 和 Player 热更新窗口。连续开关选择器 100 次的峰值采样从约 918.5 MiB 降到 93.8 MiB，仍有分配增长，不是长期内存稳定证明。

GLB 另跑 `pwsh -NoProfile -File editor/verify.ps1 -Models -Live`。Editor 解释器与原生各 4 项通过，2D 和 3D 工程副本均通过模型检查、修订冲突、实际编辑及 GPU 读回。场景视图与原生预览的区别见[模型工作流](static-models.md)。

Framework233 的独立消费测试入口为该仓库的 `tools/test-framework.ps1`。25D 的 `scripts/package.ps1` 生成新 ZIP，并在解包目录运行原生 `--smoke`。两者都不是模板测试的前置步骤。

**验证边界**：以上桌面应用实测限 Windows x64，不能外推到 macOS 或 Linux。存在本地 MSI 不代表已正式签名发布，支持指定模板也不代表任意游戏工程都可跨端构建。

## 启动场景与打包核对

新建工程的 blackengine.project.json 声明 `"scene":"assets/main.scene"`，内容仍是可读的 be.scene/1。默认 main 组必须解析到它，不能只放同名文件却指到另一份数据。旧工程未声明 scene 且没有 main.scene 时沿用 game.scene.json，不在打开工程时迁移。启动场景和项目业务工具栏相互独立，默认工程不带 Editor 按钮。

- 默认玩家把主场景烘焙成 BE2，Windows 资源 303、Android/Web 的 base.bemesh、iOS 的 default.bemesh。night 或显式变体启动另一份场景时，主场景仍以 Windows 304 或 main.bemesh 随包。这里保证主场景网格入包，不等于内置运行时任意切场景，也不把项目编辑器代码打入包。
- 软件演示的 Game.exe 同样嵌入 303，但画面仍由原演示代码绘制；2D 精灵玩法仍用图集。独立 -Graph、裸 -Scene 与 Replay 不走工程入口规则。
- 运行 `pwsh -NoProfile -File tools/test-project-main.ps1` 检查六个模板组合及拒绝路径。追加 `-Packages <根目录>` 时要求同一未修改的 demo3d gameplay 工程，main、night 两组按下方命令生成；逐个回读 Windows PE、APK、AAB、iOS 源码包和 Web，与从场景独立烘焙的字节比对。跨平台回读不替代安装测试。另见[参数回归](scene-matrix.md)。

```powershell
$root = Join-Path $PWD ("build/main-check-" + [guid]::NewGuid().ToString("N"))
$null = New-Item -ItemType Directory -Path $root
$p = "$root/Orbit"
& ./tools/templates.ps1 -Action Create -Id demo3d -ScenePreset gameplay -Project $p
foreach ($g in 'main','night') {
    foreach ($target in 'windows','web','ios','android') {
        & ./tools/player.ps1 $target -Project $p -AssetGroup $g -OutDir "$root/$g/$target"
    }
    & ./tools/player.ps1 android -Project $p -AssetGroup $g -AppBundle -OutDir "$root/$g/android"
}
pwsh -NoProfile -File tools/test-project-main.ps1 -Packages $root
```

## 按渲染类型创建工程

运行 `pwsh -NoProfile -File tools/be.ps1 init template` 查看模板。将目录换成一个尚不存在的路径。

```powershell
pwsh -NoProfile -File tools/be.ps1 init template 3d ./MyWorld
pwsh -NoProfile -File tools/be.ps1 init template hd2d ./MyHybrid
pwsh -NoProfile -File tools/be.ps1 init template 2d ./MySprites
```

3D 和 HD2D 的 `blackengine.project.json` 默认声明 dynamicGi、virtualGeometry 和 virtualShadows。新建会话从首个地面范围生成两个叶簇与一个父簇，用玩家位置选择可见地面、采样间接光并请求虚拟阴影页。HD2D 还初始化精灵光照。纯 2D 仅带精灵相关的渲染模块。已有工程不会自动改写。

移动模板保留 68 个姿态值，另用 Wang 的 project_light 传递 RGB24 间接光，供 Metal 和 Vulkan 着色器使用。地面簇选择与阴影页驻留是会话数据。导入模型仍走原网格绘制，未自动转换为流式虚拟几何体。初始化加速结构也不会自动启用硬件光追。各平台的默认图形接口和线程归属见[渲染后端](graphics-backends.md)与[线程调度](threading.md)。
