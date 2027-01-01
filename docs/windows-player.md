# Windows x64 原生 Player

从可玩工程或参考场景构建可安装的 Win32 图形程序，不打包 WebView、WebAssembly、浏览器或 Wang CLI。
这是原生打包和资源更新的验证路径，不是通用工程导出器，不代表 Unity Player 兼容性或已通过发布审查。

## 构建、安装、验证

Windows 10/11 x64，pwsh 7.7+，Node.js（仅用于资源导入和验证），相邻的 Wang Release、Visual Studio 2022 的
MSVC x64 工具、Windows SDK 的 UCRT 与桌面头文件/库、WiX 5、Windows SDK FXC 和 [D3D12 FL 12_0](windows-graphics.md) 硬件。

Win32 宿主在构建中从兄弟 Wang 仓库的当前 Release 标签构建 ABI 2 静态运行时，需要 Rust `x86_64-pc-windows-msvc` 工具链。PE 内嵌经过校验的 Windows Wang 字节码、工程字节码和 BE2 场景。2D 和 3D 玩法桥接已在 Apple Silicon 上无窗口验证，Windows x64 打包、安装和 GPU 验证待补。源码热重载、嵌入 Editor Play、粒子和 Duo 联机暂时会明确报错。
独立通道、行为和标准游戏探针会实际打开 XAudio2 默认输出设备进行零增益测试；没有可用音频设备时这项验证不能通过。

Windows 静态 Embed **源码构建**要求事先独立准备并验证 Rust 工具链及离线 Cargo 缓存，不再从 PATH 自动选择 Rustup 代理或下载缺失组件。将 `BE_WINDOWS_ISOLATED_RUST_ROOT` 设为绝对普通目录，该目录必须与当前及默认 Rustup/Cargo home 不重叠，包含 `rustup/toolchains/<工具链名>` 与 `cargo`；工具链需包含 x64 MSVC 的 Cargo、rustc、组件清单和标准库。`BE_WINDOWS_RUST_TOOLCHAIN` 指定该已安装工具链的单一目录名；`BE_WINDOWS_RUST_CARGO_SHA256` 和 `BE_WINDOWS_RUST_RUSTC_SHA256` 必须分别设为**事先从可信发行来源验证过的**两个直接可执行文件的小写 SHA-256。构建以 `--locked --offline` 使用缓存；缺少依赖时明确失败，不自动联网补全。已准备好的静态 SDK 缓存无需重复构建。

执行期间仅在子流程调用范围临时设置独立 `RUSTUP_HOME`、`CARGO_HOME`、明确的 `RUSTUP_TOOLCHAIN` 和 `RUSTC`，清除会覆盖编译器选择的包装器及继承的 Rust 标志，结束后恢复原进程环境。此限制旨在避免意外触发全局 Rustup 同步；它不是针对恶意工具或可信源码中主动联网行为的安全沙箱，不提供正式资格，也不改变现有 Wang 源码、SDK、签名或发行校验。

Windows 本机先设置 `$env:CWANG='0'`，可用 `wang test tests/windows-isolated-rust-behavior --strict` 及其 `--native` 版本运行隔离行为测试：它使用合成文件和模拟进程调用，不运行 Cargo 或 Rustup。`tests/windows-isolated-rust-contract` 另有 VM、native、WBC 源码契约测试；这些检查均不能代替真实 Rust 构建或 SDK 资格验证。

### 可选的基础窗口适配

源码 Player 入口默认保留工程指定的 `Width` / `Height` 行为。仅对 Windows gameplay 工程显式传入 `-AdaptiveDisplay` 时，顶层游戏窗口才尝试按显示器工作区选择客户区尺寸、响应 DPI/显示变化，并支持 F11 无边框全屏及恢复；不会修改系统显示模式。探针使用既有尺寸与 DPI 路径，Editor Play 不支持该选项。例：

```powershell
pwsh -NoProfile -File ./tools/player.ps1 windows -Project ./MyGame -PreviewOnly -OutDir ./build/adaptive-preview -AdaptiveDisplay
```

这是基础窗口适配而不是完整的显示设置系统：手动调整或最大化后不提供恢复自动模式的菜单，分辨率选择和持久化尚未实现，Snap/快捷键、真实跨屏 DPI 和 GPU 玩家路径仍需各自验证。Per-Monitor V2 不可用时将提示画面可能不够清晰；可用性不构成 Windows 发行资格。

源码契约检查可运行 `wang test tests/windows-adaptive-contract/src/WindowsAdaptiveDisplay.test.wang --strict` 和相同命令的 `--native` 版本；这只检查选项和条件编译接线，不等于 Win32 消息测试。得到可信 Windows Player 后，可分别对默认和 opt-in 产物运行 `pwsh -NoProfile -File tools/windows/test-present.ps1 -Exe <Player.exe> -GraphicsBackend d3d12`，该现有检查覆盖窗口尺寸变化、最小化/恢复及呈现；它本身不覆盖 F11、跨屏 DPI 或显示拓扑变化。当前 Win32 事件探针尚未纳入此仓库的 Wang 持续测试，正式 Player 和多屏验证仍需单独完成。

如果 PATH 上没有合适的 WiX，可用 .NET SDK 安装到本仓库的构建目录：

```powershell
dotnet tool install wix --version 5.0.2 --tool-path build/wix5
# 单层参考包：完整独立通道回归，不安装
pwsh -NoProfile -File ./tools/player.ps1 windows -Graph ./assets/player.graph.json -AssetGroup main -OutDir ./build/windows/legacy
# 多层参考包：验证材质与整包切换，不安装
pwsh -NoProfile -File ./tools/player.ps1 windows -Graph ./assets/layers.graph.json -OutDir ./build/windows/layers-legacy
# 行为安装包：预烘默认组，安装后验证按键、定时切换、状态迁移和离线冷启
pwsh -NoProfile -File ./tools/player.ps1 windows -Graph ./assets/behavior.graph.json -VerifyInstall
# GLB 模型安装包：离线启动、按键、整包模型热更、坏包保留、离线重启和删除恢复
pwsh -NoProfile -File ./tools/player.ps1 windows -Graph ./assets/models.graph.json -VerifyInstall
# 不安装：底层 BE2 构建及 EXE 资源缺失、截断和损坏回归
pwsh -NoProfile -File ./tools/windows/test-base-scene.ps1
# 不安装：生成并打包两份静态用户场景，覆盖无行为表和自定义初态
pwsh -NoProfile -File ./tools/windows/test-authored.ps1
```

也可设置 `WIX_EXE` 指向已安装的 WiX。MSVC 安装需提供 vswhere。若机器只有 MSVC、没有完整 SDK，
构建工具也可使用 NuGet 缓存内的 `Microsoft.Windows.SDK.CPP` 与 `Microsoft.Windows.SDK.CPP.x64`
（同版本 10.0.26100.9457）；不自动联网或安装。测试过的缓存版本和安装方式：

```powershell
# 仅在缺少 Windows SDK 时使用；示例使用 .NET 11 SDK。
New-Item -ItemType Directory -Path ./build -Force | Out-Null
@"
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup><TargetFramework>net11.0</TargetFramework></PropertyGroup>
  <ItemGroup>
    <PackageDownload Include="Microsoft.Windows.SDK.CPP" Version="[10.0.26100.9457]" />
    <PackageDownload Include="Microsoft.Windows.SDK.CPP.x64" Version="[10.0.26100.9457]" />
  </ItemGroup>
</Project>
"@ | Set-Content ./build/sdk.csproj
dotnet restore ./build/sdk.csproj
```

- 统一入口从 `assets/player.scene.json` 构建参考场景，也可传 `-Scene`。构建脚本在临时目录生成 Win32/DXGI 宿主，使用 MSVC `/MT` 构建 x64 图形程序。Wang Embed 在同一进程执行随包 WBC。缺少编译器、GPU、SDK 或 WiX 时构建失败。
- 构建时选择 `-Graph` 或单独指定 `-Scene`、`-Texture`、`-Audio`，不能混用。
  `-Texture` 接收 PNG、调色板 JSON 或层描述文件，先转为 BTX1 或 BTX2，再用 Windows SDK 内的 rc.exe 将原始字节
  编入 EXE 的 RCDATA（资源 ID 301），随 EXE 一起装入 MSI。不需要额外的贴图文件、网络或编辑器。
  未提供时使用 1×1 白图。带贴图的版本缺少指定资源或资源格式错误时拒绝启动，绝不静默回退。
- 可选的 `-Audio` 将音效定义烘焙为 BAK1，以 RCDATA 302 编入 EXE。支持不带音效的构建，
  运行时无需 WAV 解码器。贴图与音效可独立选择。
- 含 GLB 的场景在构建时烘焙成 BE2，由 `tools/windows/build.ps1 -BaseScene <绝对路径.bemesh>`
  以 RCDATA 303 整块编入 EXE。仅场景和导入器选中的静态网格决定顶点，不附带 GLB 文件或运行时 glTF 解析器。
  `-BaseScene` 接收最终字节，不重新着色；资源图的首包颜色由上层烘焙时写入。
  统一入口也会把纯图元工程烘焙为 BE2。底层打包要求提供烘焙结果；缺失、无效或层绑定不匹配时拒绝打包。
- 不传 `-Project` 的引擎示例输出 `dist/windows/BlackEnginePlayer.exe`、`blackengine-player-0.3.0-windows-x64.msi`、
  `update-player.ps1`、`update-bundle.ps1` 和 `SHA256SUMS.txt`。版本从 wang.toml 读取，可传 `-OutDir`。
- 仅加 `-VerifyInstall` 时执行真正的 MSI 静默安装，保留当前用户的安装与开始菜单快捷方式。
  引擎示例安装目录为 `$env:LOCALAPPDATA\BlackEngine Player`；支持同版本重装，禁止旧版本覆盖新版本。
  启动后按 Esc 或关闭窗口退出。可从系统“已安装的应用”卸载；资源缓存位于独立目录。
- 安装后校验注册表项、快捷方式和三个文件的 SHA-256，再从安装目录启动程序。
  测试用隔离的临时用户数据目录，同一进程完成热更与回滚，再启动新进程验证离线恢复，不读写用户的正式缓存。

### 从 Wang 游戏工程运行

新工程的 `player.settings.json` 持久化 `applicationId`、三段版本 `version` 和构建号 `build`。
已有 GPU 工程缺少该文件时先执行一次
`pwsh -NoProfile -File ./tools/player-identity.ps1 -Project ./build/game3d -Initialize`；
也可加 `-ApplicationId com.example.islands` 指定自有标识。标识不是从目录或游戏名推导的。
复制或移动工程继续使用原标识，因此发布独立游戏时必须分配不同标识，不能只改标题。
项目构建缺少有效身份时直接失败，不改为安装引擎示例。

| Windows 项目项 | 位置或规则 |
| --- | --- |
| 发行包 | `dist/projects/<id>/windows/blackengine-player-<version>-windows-x64.msi`，可用 `-OutDir` 覆盖目录 |
| 当前用户安装 | `%LOCALAPPDATA%\BlackEngine\Apps\<id>\BlackEnginePlayer.exe`，同目录有两份更新脚本 |
| 默认热更缓存 | `%LOCALAPPDATA%\BlackEngine\Games\<id>\BEP1`，EXE 和随包的两份更新器使用同一路径 |
| 注册表 | `HKCU\Software\neko233\BlackEngine\Apps\<id>`，含 Id、Version、Build、Path |
| 开始菜单 | 标题去除文件名不安全字符、最多 36 字符，附完整 `(<id>)` 避免重名 |

MSI 用标识和不同角色派生稳定的 UpgradeCode 和各组件 GUID，升级时替换该游戏的旧产品。
比较版本只看三段 `version`；`build` 写入注册表和验证结果，不参与 MSI 版本排序。
同版本允许重装，阻止低版本覆盖高版本。资源签名版本、MSI 版本和构建号相互独立。
目录隔离不是安全沙箱；各游戏仍应使用自己的受信公钥。项目请调用其安装目录下的更新器，
而不是下面引擎示例的路径。使用仓库通用脚本更新项目时，必须显式传 `-ApplicationId`。

```powershell
# 只对不存在的新项目目录执行 Create。已有工程从 Verify 开始。
pwsh -NoProfile -File ./tools/templates.ps1 -Action Create -Id demo3d -ScenePreset gameplay -Project ./build/game3d
pwsh -NoProfile -File ./tools/templates.ps1 -Action Verify -Project ./build/game3d
pwsh -NoProfile -File ./tools/templates.ps1 -Action Play -Project ./build/game3d
# 独立竖屏包，不安装
pwsh -NoProfile -File ./tools/player.ps1 windows -Project ./build/game3d -Portrait -OutDir ./build/windows/gameplay/portrait
# 按项目标识分目录构建，实际安装并从安装目录重新验证
pwsh -NoProfile -File ./tools/player.ps1 windows -Project ./build/game3d -VerifyInstall
# 额外回归：另建工程，只修改目标坐标后重建并检查快捷方式、移动和拾取
pwsh -NoProfile -File ./tools/windows/test-game.ps1
```

有 `src/gameplay.wang` 的 Windows 模板工程固定使用 D3D12 和 DXGI。旧配置若指定 `wgl`，请将构建档案的 `renderer` 改为 `d3d12` 或 `auto`。Build、Verify、Play 都会重编并验证，只有 Play 自动
打开可交互窗口。也可双击项目中的 `build/Play Game.lnk` 启动最近一次成功构建，不需再次安装。
快捷方式和 Play 以 `--preview` 启动 `build/player/Game.exe`，仅此进程使用项目内
`build/player/BlackEngine/Games/<id>/BEP1` 缓存。直接运行不带参数的 EXE 使用该游戏的常规用户缓存。
只有 Live 的 `-PreviewOnly` 使用其临时会话的 `BlackEngine/Player` 路径，不生成 MSI。
移动项目目录后需重新构建以更新快捷方式。项目内的 `build/native-windows/` 包含安装介质、
更新脚本与 `evidence/`，不替换已安装的 Player。

与仅选择 `-Graph` 的场景预览不同，`-Project` 同时编译项目 Wang 代码和烘焙
`assets/game.graph.json`。只构建可信源码。角色移动、目标判定、得分、重置和视角由项目控制，
不是宿主内置的演示录制。3D 参考项目用 WASD 或方向键移动，Q/E 旋转相机，空格拾取，R 重置，
Esc 退出；标题栏显示项目名称和得分。模拟按 60 Hz 推进，每帧最多补 8 tick；
跨帧短按保留到下一步，失焦后清空按键并停表。窗口按可用工作区等比适配，
正常运行按实际客户区像素绘制；竖屏时同时缩放投影 X/Y，保持目标可见，不先绘制低分辨率图再放大。

每个窗口只创建一个项目会话。3D 每帧提交 17 个四分量向量，首项为相机角、分数、闪光值与目标数，
后 16 项为各角色的位置偏移和偏航角。偏航角 100 表示隐藏。无行为表的游戏中，标记 `spin` 的物体
每消耗一个 60 Hz tick 自转 1°，失焦停止，R 重置相位。场景热更替换网格和材质，
不替换会话，也不重置分数。默认预览及发行版修改 Wang 源码后要重新构建，不通过资源更新下载可执行代码。

### 本机开发：保留进度替换玩法

仅对可信的 Windows GPU 工程使用。请将仓库放在本机固定盘的普通目录，不要使用网络共享或目录联接。

```powershell
pwsh -NoProfile -File ./tools/live-graph.ps1 -Launch -WatchCode -Project ./build/islands
```

窗口中移动角色，再修改工程 `src/gameplay.wang` 的函数体并保存。例如将
`ticks * session.speed` 改为 `ticks * session.speed * 2`，下一代通过校验后移动速度加倍。
窗口和渲染器不重建。原有角色位置、已拾取目标、当前速度和按键保持；全局变量重新初始化。
更改类布局、模板或应用身份时关闭预览再重启。不要跨代保留线程、原生句柄或指针。

只有显式的 `-WatchCode` 预览会生成加载器。普通 Live、普通预览、安装包不加载玩法 DLL。
每次预览使用独立目录 `build/graph-preview/<会话>/native`。编译器生成不可覆盖的
`game-<代号>.dll` 后原子写入 `code.ready`；这只表示编译完成。播放器在渲染线程轮询，
只从 EXE 所在目录读取固定文件名，检查代号递增、文件类型、64 MiB 上限和 SHA-256。
加载时系统依赖限于 System32。通过 ABI 检查后，旧实例生成最多 4 MiB 的快照；
新模块先从副本恢复，试跑零步帧和 2D 精灵批次，成功后再恢复原快照用于接管。
旧实例由创建它的模块销毁，随后才卸载该模块。

`code.status` 写入 `accepted:<代号>` 或 `rejected:<代号>`。识别不到合法代号的标记被忽略。
编译失败或候选校验失败不主动清空正在运行的游戏，修正后保存，等待更高代号。
载入成功不等于任意玩法都可安全运行：本地哈希不是签名，预览目录必须可信。
没有进程隔离，错误原生代码可能使整个预览进程崩溃或挂起。该功能不是发布渠道，也不写入游戏存档。

### 2D GPU 实战

```powershell
# Create 只执行一次。Verify 不安装；Play 打开游戏。
pwsh -NoProfile -File ./tools/templates.ps1 -Action Create -Id demo2d -ScenePreset gameplay -Project ./build/game2d
pwsh -NoProfile -File ./tools/templates.ps1 -Action Verify -Project ./build/game2d
pwsh -NoProfile -File ./tools/templates.ps1 -Action Play -Project ./build/game2d
pwsh -NoProfile -File ./tools/player.ps1 windows -Project ./build/game2d -Portrait -OutDir ./build/windows/sprites/portrait
pwsh -NoProfile -File ./tools/player.ps1 windows -Project ./build/game2d -VerifyInstall
```

2D 和 3D 使用相同的按项目标识隔离规则，两个不同标识的 MSI 可同时安装。
WASD、方向键或鼠标左键拖动控制移动，自动攻击；升级暂停时用数字键 1/2/3、数字小键盘或点选三张卡。
按 R 或点右上角图标重开，失焦清空输入并停表。未验证实体触摸屏。

2D 的 `src/main.wang` 负责模拟，`src/gameplay.wang` 按实际客户区宽高提交有序的世界与 HUD 精灵。
原生 WGL 每帧只上传有效实例（1–1024 个、每个 32 字节），用一个实例化绘制调用按顺序混合。
着色器从单层 512×512 BTX1 图集按整数像素读取 32×32 图块，避免相邻图块串色。
按窗口像素绘制，不放大软件帧缓冲；像素画的细节仍受图块原始分辨率限制。
图中的 BE2 继续校验，2D 不上传、也不绘制 3D 网格。

首包和替换图集必须满足相同规格。随 2D EXE/MSI 提供的两个更新脚本默认启用
`-Sprites`；直接使用引擎仓库脚本时，应给 `update-player.ps1 -Texture` 或
`update-bundle.ps1` 额外传入 `-Sprites`。不合规格的图集不能替换已接受记录及活动文件。
播放器也会独立校验，外部写入的错误图集不会覆盖进程中有效的 GPU 资源。冷启时若活动文件
已被外部工具破坏，只能使用内置资源，或由更新器从有效签名记录离线恢复。

### 自定义场景的构建验证

`tools/player.ps1 windows -Scene <场景路径>` 与 `-Graph <资源图路径>` 自动选择探针。
内置参考输入通过场景源指纹（忽略 BOM 和 CRLF 差异）、图颜色和烘焙资源摘要识别，依旧执行原有严格回归。
识别不看文件名、帧颜色数或行为 key。直接改写 `assets/player.scene.json` 也会按自定义内容验证。
若有意改变参考资产，应复核对应测试后同步更新 `tools/windows/probe.ps1` 的指纹。

日志显示 `profile=authored` 时，探针逐像素检查 320×180 WGL 首帧，要求至少一个像素与清屏色
`#152138` 不同。只有清屏色的首帧仍会阻止出包；请检查相机、遮挡和颜色。无需五种颜色、旋转、
变色、音效或贴图。探针核对实际采样层；有行为表时，还按源场景（预烘包按 BE2）核对初态、颜色、位移与三角形数。
连续绘制 120 帧只记录差异，不强求画面变化。另用签名的渐变三角形验证 GPU 输出、损坏整包保留旧画面、
删除覆盖恢复首帧和离线冷启，不改写用户场景。

## 项目资源签名 BEP1

项目的 BE1、BE2、BE3、BE4、BE5 均签名 ASCII
`BEP1:<applicationId>:BE<kind>:<资源版本>:<哈希>`，不签入产品版本、构建号或标题。
对外索引仍是 `BE<kind>:<资源版本>:<哈希>:<签名>`。应用 ID 来自本地构建，
安装的两份更新脚本固定此值，拒绝修改或清空。即使用同一个发布密钥，另一游戏或无域示例的
签名也不能推进本游戏的版本，离线重建活动文件时仍验证域和签名。非项目示例只接受无域签名。

已有项目需在**新的发布目录**按项目重新签发，旧版项目缓存与已接受版本记录不迁入 BEP1，
不回退读取，也不会自动删除。升级游戏但沿用同一应用 ID 时，可继续使用已验证的 BEP1 缓存。
示例中的 `$signer` 是本地 P-256 发布密钥句柄；公开验证密钥需通过可信渠道提供。

```powershell
$project = './build/garden-v2'
$id = (& ./tools/player-identity.ps1 -Project $project).applicationId
& ./tools/publish-bundle.ps1 -Project $project -OutDir ./release/garden -Signer $signer -Version 1
$tools = Join-Path $env:LOCALAPPDATA "BlackEngine/Apps/$id"
pwsh -NoProfile -File "$tools/update-bundle.ps1" -SourceDir ./release/garden -PublicKey ./publisher.der
pwsh -NoProfile -File "$tools/update-bundle.ps1" -Offline -PublicKey ./publisher.der
```

单资源发布用 `publish-player.ps1 -ApplicationId $id`。工具的 `-ValidatePayload` 只检验内容格式，
不能替代签名验证。Live 使用同样的项目签名和独立会话，不读取正式安装缓存。
上述约束保护的是更新器接受过程，并不防止同一用户直接修改本地活动文件或替换程序。

### 项目速度、日夜与粒子：BPK3 / BPK4

在可信工程启动 `pwsh -NoProfile -File ./tools/live-graph.ps1 -Project ./build/garden-v2 -Launch`。
保持窗口打开，修改 `game.settings.json` 的 `speed`（整数 1–4）和 `palette`（0 选图默认组，1 选 `night`）。
Live 会重新签发 BE4。正式发布则用上面的项目命令，递增资源版本后再运行安装版更新器。
若希望跟随日夜变化，在线与离线均省略 `-AssetGroup`。从第一次更新起显式传 `-AssetGroup main`
会在该缓存固定主组，但仍接受新速度；不能在同一缓存与自动选择交替使用。初始预烘组不会固定远程选择。
标题、分辨率、项目身份、Wang 源码不属于下载的游戏数据。本机源码预览另见上文。

无粒子文件时项目发布器使用目录头 `BPK3:<rollout>:<默认组>:<速度>`，速度严格为一个 ASCII 数字 1–4。
签名域仍是 BEP1，分块和选组规则与 BPK2 相同。安装版更新器验签并组装本地 BEP3，
第 23 字节（从零计）存数值 1–4。只改速度时可以复用全部分块和现有 GPU 资源。
播放器在渲染线程验证完整资源、预备上传后，在本帧模拟前调用 `BEGameSpeed` 修改原有会话；
保留位置、得分与按键。无效更新保留旧状态；接受旧格式 BPK1/BPK2 或移除覆盖时恢复编译时速度。
离线恢复可重建已接受的速度和资源，不含跨进程存档。

项目含 `assets/particles.json` 时使用 [BPK4](live-particle-settings.md)。安装版工具按实际构建绑定粒子支持，不能用参数为已裁剪的程序启用发射器。对应的本地 BEP4 从偏移 24 写入十个小端 int32，资源从偏移 64 开始。只改倍率或粒子可复用已验证驻留资源。移除文件后重新签发的 BPK3 恢复内置粒子，不等于停发。

## 图形、场景与纹理更新

以下通道命令以未绑定项目的引擎示例为准。

纯图元包通过 Wang 几何入口取得几何、光照和相机。带 303 的包在启动时一次读取该资源，先核对长度
和编译时记录的 SHA-256，再走与下载 BE2 相同的数值、行为和材质校验。资源缺失或损坏时即使有缓存
也拒绝启动，不回退到图元。摘要用于发现损坏，不是 EXE 发行签名。主循环使用已解码的行为表和 GPU 缓冲；
无需每帧读取模型。两条路径都使用 Wang 的旋转和行为推进。预览宿主使用
Win32 WGL，沿用 Android 顶点着色器和片元着色器，编译时改为桌面 GLSL 330。
整包几何仅在初始化和热更时上传 VBO；每帧用一次 `glDrawArrays` 绘制全部不透明三角形。
普通帧只变更 uniform，不回读 GPU。
这是独立的 OpenGL 预览宿主，不是引擎正式 Vulkan 后端或 D3D12 支持声明。

**内置场景使用第 2 层或更高层时，只接受 BE4 整包，不读取任何独立资源覆盖。**
单层或无贴图场景仍可使用下面的独立通道。安装目录的独立通道更新器需要 pwsh 7.4+，
整包更新器需要 pwsh 7.5+；Player 本身不需要 PowerShell。示例中的公钥应来自可信渠道，
资源目录为同一签名方用 `tools/publish-player.ps1` 生成的本地目录：

```powershell
$updater = Join-Path $env:LOCALAPPDATA 'BlackEngine Player/update-player.ps1'
pwsh -NoProfile -File $updater -SourceDir ./release -PublicKey ./publisher.der
pwsh -NoProfile -File $updater -Scene -SourceDir ./release -PublicKey ./publisher.der
pwsh -NoProfile -File $updater -Scene -Offline -PublicKey ./publisher.der
pwsh -NoProfile -File $updater -Texture -SourceDir ./release -PublicKey ./publisher.der
pwsh -NoProfile -File $updater -Texture -Offline -PublicKey ./publisher.der
```

BE1 是 RGB24 颜色，BE2 是整场景 GPU 网格和相机参数，BE3 是独立细节纹理。更新器负责验证签名、版本、摘要与数据，再原子写入
`$env:LOCALAPPDATA\BlackEngine\Player`。窗口活动时每秒检查一次 `active.rgb.txt`、
`active.bemesh` 与 `active.betex`。有效的颜色只覆盖开启 `tint` 的材质。几何接收 1–65536 个三角形的 little-endian float32；
宿主再次检查长度、数值、颜色和每个三角形的材质编码，遇无效文件保留现有 GPU 数据。移除覆盖文件后恢复内置值，
不重置动画时钟。更新器不常驻，不更新可执行代码或着色器。播放器读取本地已激活文件而非每帧验签，
同一用户直接修改合法格式的本地文件可改变画面；这不是防篡改保护。

### BE2 场景行为

打开行为参考包，英雄方块默认旋转。空格或左键为主操作：切到绿色、抬高 0.35 并停止旋转；
数字 2（含小键盘）或右键为次操作：变为金色、抬高 1，反转两秒后回到默认状态。
具体目标由当前状态行定义。按键同时触发音效，音频缺失不阻断动作，长按重复消息不触发。
焦点丢失、窗口隐藏、最小化或系统挂起时不积累行为时间；恢复焦点后从原游标继续。

BE2 前 21 个 float32 不变。索引 21 为 -16777216 时，后面是 key、初始 ID 和 12 行定长状态，
首顶点从索引 120 开始；原字节上限不变，实际三角形数为 1–65533。无表时仍从 21 开始。
更新器与播放器都检查整数范围、状态顺序、跳转目标、定时配对、尾部补零和剩余几何。
状态表与 VBO 同时切换，不上传到顶点缓冲。仅支持有界数据，不下载或执行脚本。

Win32 适配层把前台时间换算为 60 Hz 整数 tick，保留不足一 tick 的时间，每帧最多补 240 tick。
每次事件或到期计算都调用 Wang AOT 的 `windows_step`，跨越多个到期点时按返回的剩余 tick 再查表调用。
角度按当前相位绘制，纵向位移仅作用于 spin 组，行为色仅作用于 tint 组，未指定行为色时使用原颜色规则。
独立 BE2 与 BE4 都按 key 和当前 ID 迁移：两者保留则沿用状态、年龄和角度；否则从新表初态开始。
独立 BE1、BE3、BE5 和失败的热更不会重置行为。冷启先读取已激活缓存，再绑定初态，不继承首包游标。

### BE3 纹理

```powershell
pwsh -NoProfile -File ./tools/cook-texture.ps1 -OutFile ./build/player.betex
# $signer 为持有的 P-256 签名句柄，沿用同一密钥，独立递增 BE3 版本。
& ./tools/publish-player.ps1 -Signer $signer -Version 1 -Texture ./build/player.betex -OutDir ./release
```

更新器读取 `texture.txt` 和按 SHA-256 寻址的 `.betex`，不改变 BE1 或 BE2 的版本。
WGL 统一使用 `GL_TEXTURE_2D_ARRAY`，通过 `glTexImage3D` 一次上传并回查实际深度。BTX1 和白图均为单层。
BTX2 按层连续存储等尺寸 RGBA8 数据；宽高各 1–2048、深度 2–64、总像素最多 4194304。
上传前检查头和完整字节数，不依赖 GPU 隐式截断。数组绑定在 unit 0，线性过滤、重复寻址、无 mip 链。
UV 来自动画前的局部坐标，按法线主轴平面投影，每世界单位平铺一次；Alpha 是纹理强度。

参考 `assets/layers.scene.json`。节点的 `layer` 为 0 时不采样，1–64 对应数组索引 0–63。
`spin` 和 `tint` 分别控制旋转和颜色覆盖。BE2 每个顶点第 11 个 float 为精确整数编码：
0 是无贴图静态材质，1 是第一层且旋转、着色；256–515 编码为 `256 + 4*layer + spin + 2*tint`。
绑定角色 1–16 时使用 `actor*1024 + material`，此时 material 只能是 256–515，不能使用 0 或 1。
不运行项目逻辑的普通预览包仍会验证角色号，并使用零偏移、零旋转。
同一三角形的三个值必须一致。独立 BE2 不能引用第 2 层或更高层，即使独立 BE3 已有 64 层。
独立 BE3 可以是数组；移除覆盖恢复包内纹理或无贴图包的 1×1 白图。
签名整包在更新器提交记录之前核对网格层号和数组深度，离线恢复时同样核对。宿主还会在分配新 GPU 资源之前
检查内置和待激活的每组数据；层数不足时不替换原来的资源。

### BE5 音效

按空格或单击左键播放音效 1，按数字 2 或单击右键播放音效 2。没有对应音效时不播放。
不自动播放，不响应按键长按重复。首次有效操作才初始化 XAudio2；默认输出设备失败时通过
`OutputDebugString` 报告错误码，不终止图形。窗口失焦、最小化或系统挂起时停止全部声部并释放音频设备。
恢复后需要重新触发。最多同时 8 个声部，满时忽略新触发。

```powershell
pwsh -NoProfile -File ./tools/cook-audio.ps1 -Audio ./assets/player.audio.json -OutFile ./build/player.beaudio
& ./tools/publish-player.ps1 -Signer $signer -Version 1 -Audio ./build/player.beaudio -OutDir ./release
pwsh -NoProfile -File $updater -Audio -SourceDir ./release -PublicKey ./publisher.der
pwsh -NoProfile -File $updater -Audio -Offline -PublicKey ./publisher.der
```

在非整包模式下读取 `active.beaudio`。宿主校验 BAK1：总长不超过 6 MiB，48 kHz PCM16 双声道，
1–64 个按 ID 严格递增、以 1 开头的音效，每条 1–480000 帧，不准截断或追加数据。
通过校验后新操作使用新音效；旧声部保留对原 PCM 的引用直至播放完毕或被停止。删除覆盖时恢复内置音效。

### BE4 原子整包

Windows 不需要构建开关。整包由一个签名版本同时指定 BE1 颜色、BE2 场景、BE3 贴图与可选的 BE5 音效。
没有 BE5 依赖的整包使用内置音效，而非独立通道的覆盖。
同一版本不能更换内容，回滚需以更高版本号重新发布旧资源。示例：

```powershell
pwsh -NoProfile -File ./tools/cook-scene.ps1 -OutFile ./build/player.bemesh
pwsh -NoProfile -File ./tools/cook-texture.ps1 -OutFile ./build/player.betex
pwsh -NoProfile -File ./tools/cook-audio.ps1 -Audio ./assets/player.audio.json -OutFile ./build/player.beaudio
& ./tools/publish-bundle.ps1 -Signer $signer -Version 1 -Rgb 00FF00 -Mesh ./build/player.bemesh -Texture ./build/player.betex -Audio ./build/player.beaudio -OutDir ./bundle
$bundleUpdater = Join-Path $env:LOCALAPPDATA 'BlackEngine Player/update-bundle.ps1'
pwsh -NoProfile -File $bundleUpdater -PublicKey ./publisher.der -SourceDir ./bundle
pwsh -NoProfile -File $bundleUpdater -PublicKey ./publisher.der -Offline
```

发布时可传 `-Rollout 100` 灰度到 1%，更新时可将 `-SourceDir` 换成 `-UpdateUrl` 和 HTTPS 根地址。
更新器依赖同目录的 `update-player.ps1`。校验签名、索引和目录后，按依赖读取 256 KiB 分块，
对命中缓存的块重新计算 SHA-256。缺块时保留已验块、现役记录和已激活文件，下次只补缺失或坏块。
`-Offline` 从 `bundle/accepted.be4` 与 `bundle/chunks` 重新验证并重建 `active.bepack`，不需要网络。

窗口活动时优先检查 `active.bepack`。普通示例只接收 BEP2（偏移 23 必须为 0），项目游戏另支持 BEP3、BEP4。
宿主检查头、长度、版本、SHA-256 和每种资源的格式，
再准备独立的新 VBO 与纹理，都成功后才切换场景、纹理、颜色与音效。进程内拒绝降级和同版本不同内容；
无效替换保持上一代。移除文件后回到独立通道，动画时钟不变。SHA-256 尾部仅能发现意外损坏，
不能替代更新器的签名验证或防止同一用户修改本地缓存。

### BPK2 命名资源组

构建时的 `-Graph` 和 `-AssetGroup` 决定离线安装内容，不会锁定更新通道。
在线与离线更新均由安装目录的 `update-bundle.ps1` 选组；省略 `-AssetGroup` 跟随签名默认组，
显式指定则固定选择该组。BPK1 只能使用默认选择。

```powershell
& ./tools/publish-bundle.ps1 -Graph ./assets/player.graph.json -Signer $signer -Version 1 -OutDir ./graph-feed
$bundleUpdater = Join-Path $env:LOCALAPPDATA 'BlackEngine Player/update-bundle.ps1'
# 使用没有历史记录的新配置目录；如使用常规安装目录的资源缓存，可省略 -Cache。
$profileDir = Join-Path $env:LOCALAPPDATA 'BlackEngineProfiles/quiet'
$cache = Join-Path $profileDir 'BlackEngine/Player'
pwsh -NoProfile -File $bundleUpdater -PublicKey ./publisher.der -SourceDir ./graph-feed -AssetGroup quiet -Cache $cache
pwsh -NoProfile -File $bundleUpdater -PublicKey ./publisher.der -Offline -AssetGroup quiet -Cache $cache
# 仅对这个 Player 进程指定配置目录，不修改用户系统环境。
Start-Process -FilePath (Join-Path $env:LOCALAPPDATA 'BlackEngine Player/BlackEnginePlayer.exe') -Environment @{ LOCALAPPDATA=$profileDir }
```

首次成功更新后，选择方式与缓存绑定。即使签名默认组恰好等于指定组，也不能在同一缓存交替使用这两种方式。
BPK2 将本地选择行 `BPG1:<选择器>` 和签名记录原子写入同一 `bundle/accepted.be4`，空选择器表示跟随默认。
更换组请使用其他配置目录，不要删除现有版本记录。若中断发生在记录提交之后、图形文件激活之前，
同选择器运行 `-Offline` 即可重建。

更新器先校验全部目录行，再按 BE1、BE2、BE3、BE5 顺序仅取所选组的依赖。BPK2 目录最多 256 KiB、
512 个节点，每个包至多直接引用 32 个先前节点。多条路径可共享同一资源 ID，但同类不同 ID 不能合并。
同一块哈希全图必须对应同一字节数。未选择的包不下载也不固定其专用缓存块，错误元数据仍会导致整次更新被拒绝。
选择组不是权限控制。示例的 `quiet` 不下载 BE5，**并不静音已内置的音效**；确需无音效首包可直接预烘 `quiet`。

## 原生 Windows 帧预算

只在受信的横屏 GPU 游戏工程上运行。脚本在 `build/preview/<随机会话>/` 生成独立测量用 EXE、
`renderer.txt`、`report.json` 和 GPU 回读 PNG。普通 EXE、MSI 和 Live 不编入计时代码，也不增加运行参数。
脚本不安装、不读取现有用户缓存，不对桌面发送按键。示例工程参数保持 `speed=1`、`palette=0`。

```powershell
. ./tools/wang.ps1
$env:WANG_EXE = Get-Wang
pwsh -NoProfile -File ./tools/windows/test-frame-budget.ps1 -Project ./build/garden-v2
pwsh -NoProfile -File ./tools/windows/test-frame-budget.ps1 -Project ./build/islands
# 延长到 18000 帧，仍为固定 120 帧预热。-Frames 可选 1000 到 120000。
pwsh -NoProfile -File ./tools/windows/test-frame-budget.ps1 -Project ./build/garden-v2 -Frames 18000
```

默认客户区 1920×1080，可指定 `-Width`、`-Height`；客户区和请求不一致时失败，不改用低分辨率。
按时间顺序记录所有预热后帧，最近秩 p95 超过 `-P95BudgetMs`（默认 1000/60 毫秒）时先保存报告再报错。
回放每 600 帧按 R 重置一次，之后按 D、S、A、W 走方形，2D 每边 40 步，3D 每边 24 步。
每帧给游戏一个 60 Hz 逻辑步，不按 60 Hz 限速。断言移动帧占比至少 95%，2D 额外核对每步计数与游玩状态。
负向实测：给 islands 传 `-Frames 1000 -P95BudgetMs 0.01`，1000 帧全部超限，
脚本非零退出且报告含 `passed: false`。普通 islands 隔离构建另通过 75 次常规 GPU 回读，
未发现帧测量标记。见 `build/windows/projects/frame-reject.log`、`standard-frame-3d.log`。

添加 `-GraphicsBackend d3d12` 可改为 DXGI Present(0,0) 并按帧等待 fence。以下描述帧预算脚本的 WGL 测量路径。请求关闭交换间隔；从输入、消息循环开始计时，
包含更新检查、玩法、实例生成、输出摘要、绘制、每帧 `glFinish` 和 `SwapBuffers`。
这是 CPU 等待 GPU 完成的串行耗时，不是纯 GPU 时间、桌面实际显示帧率或输入延迟。
`durationMs` 是首个测量帧开始至末帧返回的实际时长。另记录玩法调用和精灵批次调用的平均耗时，
两者是 CPU 侧区间，包含可能的抢占。内存是预热后、中点及末尾的进程私有提交量，包含驱动相关分配，
不是显存或存活对象大小。两次连续的全分辨率 BGRA 回读、非空和帧差检查、PNG 存盘都在计时结束后。

### 本机基线与候选编译器对照

RTX 5070 Ti，WGL 4.6，驱动 610.88，1920×1080，每组 1800 帧。编译器使用 `WANG_EXE` 指定，
基线为相邻仓库 release CLI（SHA-256 前缀 `2749F948`），候选为本地
`../wang/build/frame-candidate/wang.exe`（`F32030C9`）；两者生成的玩家均由 MSVC /O2 构建。
本机还有其他平台并行工作，各组非同一时间测量。

| 工程 | 编译器 | p50 / p95 / p99（ms） | 玩法 + 批次均值（ms） | `build/preview/` 下的报告目录 |
|---|---|---|---|---|
| garden-v2 | 基线 | 0.9315 / 1.5660 / 1.9480 | 0.4015 | `32f8c518e0984e90a771cdfe6ab89c28` |
| garden-v2 | 候选 | 0.8321 / 1.2940 / 1.7462 | 0.3125 | `6a1db5eb07cd4affa6a3a4d7ba968912` |
| islands | 基线 | 0.4999 / 0.8607 / 1.1642 | 0.0289 | `d80bf0c2dd2944dc9173d6f1548bbdee` |
| islands | 候选 | 0.5468 / 0.9512 / 1.3404 | 0.0262 | `8af00cf645ba4d7c98872855c72226fe` |

四次均无超过 16.67 ms 的帧。2D 每帧最多 177 个精灵，3D 21678 个三角形。
候选版另用 `-Width 3840 -Height 2160` 各跑 1800 帧。2D、3D 的 p95 分别为 2.2705、1.8302 ms，
均无超过 16.67 ms 的帧，玩法和实例流摘要与 1080p 相同。客户区和 PNG 均为 3840×2160，
证据分别位于 `build/preview/e075cb976417458ba780016639b2e4bc/` 和
`build/preview/b57c87e753d7490e9b56f2357ccf14d7/`。隐藏窗口不证明显示器实际输出了 4K。

另对 2D 跑 18000 帧，基线、候选目录分别为 `9fd6df0b31884b21b0741a2e30311c99`、
`5e2962b8ed1849d095ec911e7040f4fd`。私有提交量从 100540416、99414016 字节增长至
111300608、110161920 字节，两个进程各自中点和末尾读数相同。候选的玩法和批次合计均值
从 0.3670 降至 0.2954 ms，但长测总帧 p95 从 1.3864 升至 1.5626 ms，不能推断整体始终更快或无内存泄漏。

三组对照均核对了测量范围内按顺序提交的 68 个姿态 float、2D 实例数和完整实例缓冲区的 SHA-256，
以及两次 GPU 回读的 SHA-256。可在同机同驱动比较两份报告：

```powershell
$a = Get-Content build/preview/32f8c518e0984e90a771cdfe6ab89c28/report.json -Raw | ConvertFrom-Json
$b = Get-Content build/preview/6a1db5eb07cd4affa6a3a4d7ba968912/report.json -Raw | ConvertFrom-Json
foreach ($field in 'format','platform','template','applicationId','renderer','width','height','frames','warmup','timing','workload','gameplaySha256','bgraSha256') {
    if (($a.$field -join ',') -cne ($b.$field -join ',')) { throw "输出或负载不同：$field" }
}
```

## 实测与限制

2026-12-12 本机 MSI 首装与同版本升级通过。WGL 4.6、NVIDIA GeForce RTX 5070 Ti。
项目证据位于 `build/windows/projects/<id>/<version>-<build>/installed/`，引擎示例位于
`build/windows/installed/`，含安装日志、PE 检查、渲染器名称、`frames.json` 和 GPU 回读 PNG。

**本机玩法编译与切换**：使用已有的原始横屏工程，只编辑测试目录中的副本；不修改安装或发行目录。

```powershell
pwsh -NoProfile -File ./tools/windows/test-game-reload.ps1 -Project ./build/garden-v2
pwsh -NoProfile -File ./tools/windows/test-game-reload.ps1 -Project ./build/islands
```

测试先通过签名 BE4 切至 2×，按住 A。第 1 代 DLL 将每个输入步推进的模拟步数翻倍。
错误摘要、缺文件、硬链接、非 DLL、代号溢出、异常尾空格、无效试跑和过期代号均未改变画面。
随后 BE4 切夜景和 3×，第 7 代改为推进三倍，进程中的游戏 DLL 从第 1 代换成第 7 代，EXE 摘要不变。
每次接管时零步 GPU 画面逐字节摘要一致，下一次输入才体现改变。实测：

| 工程 | 同一进程回读 | 跨代状态 | 证据目录，位于 `build/graph-preview/` |
|---|---:|---|---|
| garden-v2 | 24 次，PID 87500 | 敌人列表保留，模拟帧从 34 到 38，拒绝空精灵批次后继续至 42，二次接管后从 48 到 57 | `5691aa22a3be4128b36e4e6d32838425/proof` |
| islands | 28 次，PID 78796 | 得分 1、目标隐藏保持；x 从 1.76 到 1.44，拒绝空姿态后继续至 1.12，二次接管后从 0.64 到 −0.08 | `40a2d19c12bd47e5b23144349300adca/proof` |

两个测试并行时，6 次本地编译各用 6.019–11.593 秒，4 次成功接管的整帧读回各用 9–11 毫秒。
两者分别见 `timing.json` 和 `frames.json`，不含窗口模式下的文件轮询等待。
`renderer.txt` 含 `CODE` 行和游戏状态，`before.png`、`twice.png`、`night.png`、`triple.png` 是 GPU 回读。
普通预览与隔离重构的两个项目 EXE 中均未发现加载器标记。两份非预览包分别通过 60、75 次常规回读，
未安装。见 `build/windows/projects/code-release.log` 和 `code-release-3d.log`。

**两个游戏同时安装和单独升级**：以下命令从新目录开始。已有 1.0.1 的机器不要重新安装
1.0.0；可在保留两个工程和验证记录的情况下，直接运行最后一条命令并去掉 `-Upgrade`。

```powershell
pwsh -NoProfile -File ./tools/templates.ps1 -Action Create -Id demo2d -ScenePreset gameplay -Project ./build/garden -ApplicationId com.neko233.samples.garden
pwsh -NoProfile -File ./tools/templates.ps1 -Action Create -Id demo3d -ScenePreset gameplay -Project ./build/islands -ApplicationId com.neko233.samples.islands
pwsh -NoProfile -File ./tools/player.ps1 windows -Project ./build/garden -OutDir ./build/windows/projects/garden-1.0.0 -VerifyInstall
pwsh -NoProfile -File ./tools/player.ps1 windows -Project ./build/islands -VerifyInstall
pwsh -NoProfile -File ./tools/windows/test-project-install.ps1 -Upgrade
```

两份 1.0.0/build 1 安装后，脚本将 garden 复制到独立目录，仅更改其版本至 1.0.1/build 2，
重新打包并升级。garden 的 ProductCode 改变、UpgradeCode 保留，旧产品不再处于已安装状态。
两个游戏从各自开始菜单目标启动，分别通过 40、55 组 GPU 读回。另在同一隔离用户目录中，
两份游戏的安装版更新器不传 `-Cache`，写入各自签名的 BE1 和 BE4 夜景。升级后保留夜景，
移走 garden 的派生活动包，离线从 8 个已缓存资源块恢复；islands 的程序、快捷方式和全部
缓存文件 SHA-256 均未改变。此次 8 个进程的 GPU 冷启比对与文件快照：
`build/windows/projects/isolation-3a8176d8f17a4100910b261e06246663/` 下的
`isolation.json`、`islands-before.json` 和 `islands-after.json`。两个游戏均保留安装。
此前项目身份版本的安装证据另保留在 `build/windows/projects/pre-BEP1/`。

**BEP1 同版本重装与签名隔离**：两款游戏各自按原版本重新安装，未降级 garden。
以下命令要求本机有 1.0.1/build 2 的 `build/garden-v2`、1.0.0/build 1 的原工程
`build/garden` 和 `build/islands`。测试脚本使用原 garden 发布同 ID 数据，不会安装它。

```powershell
pwsh -NoProfile -File ./tools/player.ps1 windows -Project ./build/garden-v2 -VerifyInstall
pwsh -NoProfile -File ./tools/player.ps1 windows -Project ./build/islands -VerifyInstall
pwsh -NoProfile -File ./tools/windows/test-project-install.ps1 -Live
```

安装后分别通过 40、55 组 GPU 读回。使用同一个临时 P-256 密钥、同一资源摘要，
对两款游戏的五种通道分别校验异项目和无域签名：在线、离线、修改绑定 ID 各拒绝 2 次，
再验证无域脚本拒绝项目签名，共 70 次。拒绝后活动内容未变化，合法版本 2 及离线恢复成功。
另验证旧路径的活动文件未被加载或删除。13 次冷启读回包括 Live 的内置首帧和夜景，
日志与逐项证据见 `build/windows/projects/scoped-live.log` 和
`build/windows/projects/isolation-168ce44ff4fd44e3a3cdcd1aded51ce5/isolation.json`。
中文目录游戏改动探针 21 组通过，见 `build/windows/projects/custom-bep1.log`。
引入 BPK3 之前的 MSI SHA-256：garden `25C09FB2807E13E363FA385E03D24448FA98A25EA618C415AC32FEACFB150654`；
islands `471D5FC8C3F4D3B6D22CBB69DB6A10B967C75C2A8F3E92BB4352FDAD8DED605A`。

**BPK3 实装回归**：复跑上述三条命令，保留两份同版本安装。每款增加 20 次 GPU 回读，
garden 共 60 次、islands 共 75 次。持续按 D，1× 切 3×，garden 的模拟步数从 1 到 4，
islands 的 x 从 0.08 到 0.32；复用分块分别为 8、14，均未下载新块。
各拒绝 6 个签名有效的非法目录头、损坏的分块、过期版本和 3 个重算摘要的错误本地包。
旧速度继续推进一步后切 2× 夜景，画面改变但位置不动；下一步 x 从 0.56 到 0.72。
离线恢复后依次测试 2×、BPK2 恢复默认、4×、删除覆盖，x 依次为 0.16、0.24、0.56、0.64。
见各安装证据目录的 `settings.json`、`tune-day.png`、`tune-night.png` 和 `tune-offline.png`。

隔离与签名复测含 21 次回读，其中 8 次使用同一 Live 进程，在工程副本保存两次设置。
只改 3× 的发布耗时 344 ms，零块下载；改 2× 和夜景耗时 312 ms，仅下载 1 块（256 KiB）。
这是本机文件源的发布耗时，不代表公网延迟。见 `build/windows/projects/settings-live.log`
及同级 `isolation-a4301bfcb2a743be8e977eaba72efb09/` 的 `watcher.log`、`live-edit.log`。
未绑定项目的单层示例另通过 116 次回读（未安装），含对 BEP3 的拒绝，见 `build/windows/projects/sample-bpk3.log`。
本轮 MSI SHA-256：garden `23FD8BCB4CFCCB694F14FBBE724C727A1C1F966A8CC3E3456319D5D7D2518633`；
islands `271C32449590EEE3F6E22A56554760E5B9A108C6DA12A266E054617E8BBAC192`。

以下 2D、3D 记录为项目标识隔离之前的回归快照，不是现在的默认发行路径。

**2D 游戏安装版**：`build/game2d` 在 RTX 5070 Ti 上通过 Verify、打包和实际安装后验证。
横屏 960×540、独立竖屏 540×960 探针各 40 组读回。右移 24 tick，x 从 64 到 82.4；
主图集切换夜版不改变姿态，重置后静置至第 2057 tick，击杀 23、得分 288，升级暂停，
按 1 选卡恢复模拟。另验证左键拖动、右上角重开、失焦停表、XAudio2 应用内零增益和离线重启。
首轮安装记录见 `build/windows/sprites/installed/`；隐藏窗口连续 120 帧读回耗时 495 ms，
此为本机测试时间，含等待与最后一帧回读，不等同于正式游戏帧率。
`build/windows/sprites/bound/evidence/game.json` 另记录两个更新器对签名有效的 1×1 BTX1、
512×512 双层 BTX2 共 4 次拒绝；绕开预检直接写入时，播放器也保持原 GPU 帧。
引入独立应用 ID 之前的历史重装 MSI SHA-256 为 `05A29081172297F03C56D9CDF9F834D9CF01951E057877275FFCDF47EAA5853B`。见 `dist/sprites/windows/SHA256SUMS.txt` 和 `build/spr-install-final.log`，安装前、后各 40 组读回。

**3D 游戏安装版**：`build/game3d` 的标准工程通过模板 Verify、打包前探针和安装后探针，
三份 `game.json` 一致，每次 55 组 GPU 读回。向本进程的隐藏 Win32 窗口发送按键按下、抬起和焦点消息，
使用固定时钟验证，不操作系统全局键盘。窗口客户区与读回均为 960×540。D 和右方向键接力 24 tick
移动到 x=1.92；下一 tick 前短按并松开空格，分数变为 1，角色 2 隐藏。与同位置、同 tick 未拾取的
对照帧相差 2254 个像素。失焦后经过 4 秒再恢复，画面和状态不变。Q/E 可转动相机，R 恢复原点和目标。
旋转相位从移动后的 24° 变为拾取后的 25°，失焦和夜景热更保持 25°，重置归零。恢复同一视角后
推进到 144°，仅比较远离玩家的左侧宝石区域，1000 个像素发生变化。

安装目录的更新器将场景从 `main` 切到 `night`，获取 13 块、3267084 字节，复用 3 块；
同一进程中角色位置、得分和被拾取目标的隐藏状态不变。7 类错误角色编码和三角形混用错误分别
通过签名更新与重算 SHA-256 的本地整包测试，两条路径各拒绝 7 次。离线冷启时使用缓存夜景，
游戏逻辑从初始状态开始。再次更新允许第 16 个角色使用材质 256 和 263，取 1 块、复用 15 块。
连续 120 帧用时 493 ms，未重复上传场景。该数字为隐藏窗口、不限速并只读回最后一帧的结果，不是实屏帧率。

安装证据：`build/windows/gameplay/installed/` 的 `game.json`、`frames.json`、`renderer.txt`、
`base.png`、`game-control.png`、`game-pickup.png`、`game-night.png`、`game-camera.png`、
`game-reset.png`、`game-animate.png` 和 `game-offline.png`；日志见 `build/windows/gameplay/install.log`。
另在 540×960 的竖屏验证窗口完成 55 次读回，三个目标均可见，证据在
`build/windows/gameplay/portrait/evidence/`。单独的中文路径工程在 `src/Demo3d.wang`
将首个目标从 x=2.2 改到 −2.5，重建后相同输入仍到 x=1.92，但得分为 0。此变体走 21 次通用读回，
验证启动、输入、焦点及更新后的姿势恢复，不强加参考游戏的得分规则；见 `build/windows/gameplay/variant.log`。

**模型示例安装版**：`assets/models.graph.json` 在安装前后分别完成 20 次 WGL 回读，两份 `models.json`
完全相同。安装目录的 EXE 从 RCDATA 303 读取 1793832 字节，SHA-256 前缀 `5A7940916CB75B6B`。
空缓存启动绘制 13586 个三角形，15 tick 旋转改变 5406 个像素，按空格改变 7964 个像素。
同一进程启动安装版更新器，签名 `main` 与首包在相同姿态下逐像素一致；随后切换到 `night`
（视角 44°），仅取 9 个模型块、2199336 字节，复用 3 块。切换后绘制 16658 个三角形，
状态 20、年龄 30、相位 15° 保持不变，改变 17202 个像素。另以首包相机、光照和行为表只更换
顶点流，改变 12678 个像素，其中 1172 个像素发生前景与天空之间的变化，证明不只更改了颜色。

安装版更新器拒绝位置 NaN、法线无穷值、非整数 RGB、三角形混合材质、纹理缺层和行为目标不存在
6 类已签名的坏模型；将同样 6 个模型重算本地 BEP2 摘要后直接写入隔离缓存，原生程序均保留旧画面和
状态。右键仍可切换至状态 30，离线修复后新进程从状态 30 初始姿态开始。移除覆盖恢复原首帧。
记录见 `build/windows/models/install-models.log`，独立快照见 `build/windows/models/installed/`
下的 `base.png`、`model-tick.png`、`model-primary.png`、`model-night.png`、`model-offline.png`、
`model-geometry.png` 和 `model-restore.png`。以上均为隐藏窗口 320×180 读回，不是全屏性能测试。

底层 `test-base-scene.ps1` 以行为场景 BE2 绕开图元入口，核对 EXE 中每个资源字节。
9 类无效构建输入均被拒绝且保留此前 EXE；另外对测试 EXE 副本分别移除资源 ID、缩短声明长度、
翻转顶点字节，三次均在启动时报错退出，没有使用默认几何。记录在 `build/windows/base-scene/`
的对应测试目录。无 `-BaseScene` 的单层、行为和多层路径分别复测 115、52 和 26 次读回。

**自定义场景**：两份同名场景均只有一个静止平面（2 个三角形），无贴图、音效和颜色覆盖。
无行为表与 key 27、初态 77 的版本各生成一个 MSI，各实测 8 次读回、2 种颜色、7173 个可见像素，
120 帧后画面不变。将平面移出镜头后按预期拒绝出包。两个测试包均未安装，未覆盖原安装目录。
证据见 `build/windows/authored/{still,actor}/`、`off-camera/expected-failure.log`；该目录下
`recheck-behavior`、`recheck-player`、`recheck-layers` 分别记录原安装版和两个参考包的复测。

**行为示例安装版**：3 个进程共 52 次读回，内置首帧与签名 `main` 完全相同。向自己的隐藏窗口发送
键盘、鼠标及焦点消息，指定前台时间增量以精确检查 tick 边界，不向系统发送全局按键。
第 15 tick 按空格，英雄变绿，改变 4766 像素。停留 30 tick 后同一进程更新到 `night`，
只取 4704 字节 BE2，复用另外 3 块。状态 ID 20、年龄 30、相位 15° 不变，英雄变紫并升高，
改变 4916 像素。右键进入状态 30，失焦后不再推进。离线重启从 30、年龄 0、相位 0° 开始。
每代只绘制 32 个三角形，未将状态表当作顶点。见 `behavior.json` 和 `behavior-main.png`、
`behavior-primary.png`、`behavior-night.png`、`behavior-cold.png`。

安装目录更新器拒绝 16 类已签名的错误表或空几何，提交记录和场景文件不变。另绕过更新器，向隔离缓存
写入同样 16 类重新计算本地 SHA-256 的损坏包，播放器保留原图和游标。另测相同 key 的提前到期、
更换 key、移除当前 ID、12 行满表、最大 ID、零目标与自转移。每 tick 到期一次的三状态循环中，
连续 120 帧（491 ms）和一次推进 120 tick 的最终读回摘要相同，均为 ID 30、年龄 0、相位 280°。

**无行为表的多层参考包**：3 个进程共 26 组读回。多层安装快照另存 `build/windows/layers-evidence/`，
本轮重跑记录见 `build/windows/layers-legacy.log`。程序内嵌 8×8×2 的 524 字节 BTX2，初始帧和签名 `main` 完全相同。
同进程切换到 `night` 仅取 524 字节，复用其他 3 块。用全白数组和仅第二层改黑的数组分别绘制，
得到金字塔的 1406 像素覆盖区域；`main` 与 `night` 正好改变这 1406 个像素，区域外变化 0。
仅变更 BE1 时改变 4212 个像素，与第二层重叠 0。相同黑色材质移至第 64 层后画面仍与第 2 层一致。
签名缺层在线、离线校验均被拒绝，14 组重算 SHA-256 的畸形本地包均未替换画面。
离线修复后新进程首帧与 `night` 一致，移除整包后回到内置画面。见 `layers.json`、
`layers-main.png`、`layers-night.png`、`layers-mask.png`、`layers-64.png` 和 `layers-offline.png`。

**单层参考包**另做全量回归，共 115 组读回（包括独立 BE3 的 64 层数组、拒绝独立多层场景和删除回退）。
单独装入一三角形行为场景，左键进入状态 2，独立 BE1、BE3、BE5 更新及非法 BE2 不改变其游标或画面。
本次快照在 `build/windows/legacy-evidence/`，每次构建更新 `build/windows/native/`，与多层安装证据分开。
测试覆盖签名颜色、签名单三角形场景、等长原子替换、非法浮点/颜色/旋转/截断、离线恢复、
由 JSON 重新烘焙的紫色金字塔场景、拒绝版本降级、删除回退和连续动画。
带贴图版的离线首帧 `base.png` 在空缓存下得到。8×8 的 268 字节纹理内嵌于程序，GPU 首帧与
单独上传相同 BTX1 的参考帧、删除覆盖后的 `texture-reset.png` 一致（原始帧 SHA-256 前缀
`F574EF3816775F67`），与中性白图 `neutral.png` 区别明显。
纹理验证使用本地签名源：v1 全透明黑图不改变中性画面，v2 在不停机状态下生效。为与内置调色板区分，
测试数据会反转相同调色板的红色通道后再签名，不改写正式资源。版本回退、
错通道、哈希不符以及本地畸形纹理均未替换当前 GPU 图像。删除覆盖后通过 `-Texture -Offline`
验签重建，再启动安装目录中的程序；`texture.png` 和 `texture-offline-restart.png` 对应的原始帧摘要完全相同。
首次进程共上传 6 次（内置图、独立参考图、白图、透明图、细节图、恢复内置图），离线重启上传 2 次（内置图、缓存图），
120 帧连续动画期间不重新上传。上传计数见 `renderer.txt`。

音效探针向自己的隐藏窗口发送主次按键、左右键、焦点消息，不向桌面发送全局输入。
XAudio2 实际打开默认输出设备，主声部报告 2 声道、48000 Hz。探针在提交任何 PCM 前将各声部增益设为零并回读验证；
未修改系统音量或静音状态。这验证了设备和缓冲处理，不代表扬声器听感测试。
两种参考包的内置 BAK1 的 SHA-256 前缀为 `09FFF018088CD378`。单层包独立热更时，旧声部的采样进度由 2400
增至 7680、10080，PCM 摘要前缀始终为 `F6D72E83`，同时新触发使用 `811A48D4`，两者最终均排空队列。
验证了无自动播放、缺少音效 2、拒绝降级、9 种本地畸形音效、失焦停止 8 个并发声部、删除覆盖与离线冷启。
设备信息、逐次采样和声部记录见 `renderer.txt`，GPU 摘要见 `frames.json`。

整包验证使用隔离本地源与安装目录的更新器。在同一 Player 进程内，v1 绿色金字塔在灰度未命中、
v2 音效缺少末块时保持不变。移除源目录音效首块后，新更新器进程复用了 5 块，只补了最后 1036 字节。
v2 一次切换为紫色立方体及新音效；v1/v2 分别与逐通道单独加载的参考帧完全相同。
拒绝签名降级及 11 种本地坏包（包括摘要正确但音效非法），删除覆盖恢复独立通道。离线重建并启动新进程，v2 首帧与
热更新后相同（原始帧 SHA-256 前缀 `17089216DF75902B`）。v3 重新签发 v1 的资源，成功恢复原图
（`48C0694B8703CA30`）。截图见 `bundle-v1.png`、`bundle-v2.png`、`bundle-offline.png` 与 `bundle-rollback.png`。

命名组验证使用独立签名夹具（512 个节点、13820 字节）。源中不提供默认组专用块时，指定 `quiet`
只取 3 块，离线重启复用 3 块。另一配置跟随默认组，在拒绝 26 个非法目录及损坏的选中块后画面不变。
再次更新只取 1036 字节、复用 5 块，原进程从绿色金字塔切换到紫色立方体，并同时切换音效。
记录见 `graph.json`、`graph-quiet.png`、`graph-offline.png` 与 `graph-default-v1.png`、`graph-default-v2.png`。

```powershell
pwsh -NoProfile -File ./tools/windows/test-catalog-limit.ps1
pwsh -NoProfile -File ./tools/test-bundle.ps1 -Updater "$env:LOCALAPPDATA/BlackEngine Player/update-bundle.ps1" -Stress
```

单独用正式发布器与已安装更新器复测示例图：`main` / `night` 各下载 4 块、57599 字节；
`quiet` 仅 3 块、4579 字节。262144 字节目录可完整验签并离线修复，262145 字节目录被拒绝且未推进版本。
原 BPK1 回环 HTTPS 压测通过（197 次请求）。记录见 `graph-limit.log` 和 `https-compat.log`。

隐藏 WGL 窗口、320×180、32 三角形，多层安装版 `night` 的 120 帧约 489 ms
（不限速，包含最后一次 GPU 读回）。仅为小场景提交测试，不是实屏帧率、全屏性能或长期稳定性指标。

本次安装验证未覆盖：公网 HTTPS 发行服务、Authenticode 发行签名、生产渠道密钥管理、Windows ARM64 和其他显卡。
未实现：正式 Vulkan 交换链、单块内部字节级续传、任意工程无需适配导出。

## 本机双账号：独立游戏进程与存档

以下为默认离线模式。需要在两个真实进程中同步输入、分别控制角色或镜像 3D 姿态时，见[可选 WebSocket 联机模式](test-sync.md)。联机模式复用账号锁和日志，不读取或覆盖独立进度。

适用普通 Windows GPU **工程** Player（2D/3D 模板、项目 MSI 的 BlackEnginePlayer.exe 和项目构建的 Game.exe）。无参数、快捷方式 `--preview`、独立私有 LivePlayer 不读写双账号存档。以下示例只检查构建，不启动游戏：

```powershell
pwsh -NoProfile -File tools/templates.ps1 -Action Build -Project build/islands
pwsh -NoProfile -File tools/windows/check-profiles.ps1 -Project build/islands
```

第一行生成 `build/player/Game.exe` 和同目录 `Game.profiles`。第二行不执行项目，校验本地应用 ID 和 EXE SHA256，成功仅输出 applicationId。能力标记是 ASCII 字节 `BEPROFILES1:<小写SHA256>:<applicationId>`，无 BOM 或换行；缺失、不符需重新构建，**不能**用旧版忽略参数的 Game.exe 双开。标记不是签名。启动方应先锁定可信 EXE，再校验和启动。通过 ProcessStartInfo.ArgumentList 按顺序传四个独立字符串：

```text
--player-id p1 --profile-root "D:\Private Folder\profiles"
--player-id p2 --profile-root "D:\Private Folder\profiles"
```

根必须为已存在、受信任、专用、本地固定磁盘的绝对目录，不带末尾分隔符，拒绝路径穿越、重解析目录、链接存档。仅 p1/p2 合法。目录下 `<applicationId>/<p1|p2>/` 由 Player 创建，独占 session.lock，不同账号可同时打开。同进程 LOCALAPPDATA 设为该目录，独立热更路径为其下 `BlackEngine/Games/<applicationId>/BEP1`。外部签名更新器的 -Cache 要指向该完整路径。窗口标题前缀 [p1]/[p2]；嵌入窗口左键获取键盘焦点。分别向每个 HWND 发 WM_CLOSE，并等待各进程正常退出。不要强杀：只在正常退出时保存。

- player.json 是派生元数据（格式 be.profile/1、applicationId、playerId、revision、pid，已正常退出时 pid 为 0）。不是网络登录凭据，也不能凭 pid 判断锁状态。
- state.bin 是原子替换的权威进度，BEPF1 身份、递增修订、材质相位、BES1 会话（上限 4 MiB）和 SHA256。恢复后以当前安装及签名更新指定的速度为准。按项目源码摘要锁定兼容性；代码更改、档案损坏或不支持的会话类型会拒绝，旧档不覆盖。请备份后用新根目录，不要混用账号或直接修改。普通宿主不包含 Live 的 DLL 加载器。
- 此隔离界面用于本机受信任程序调试，不是安全沙箱、云同步或跨版本迁移协议；窗口焦点、输入和小数帧余量不持久化。
- 单机档案子窗与直接父窗握手后可用[性能流与批次回放](player-transport.md#单人-play-性能与绘制事件)。GPU 时间按原帧号延迟回传。回放只重绘保留的输入，不改写存档或推进模拟。联机玩家另走[成对调试](player-transport.md#联机双开成对调试)。

验证：`pwsh -NoProfile -File tools/windows/test-profiles.ps1 -Project build/islands`，再对同样构建过的 2D 参考项目执行。该脚本用独立中文带空格目录和隐藏 WGL 进程，不改系统缓存。实测 3D/2D 标准构建分别通过 75/60 帧探针；双开后输入相反方向、拒绝同账号/错误参数、逐一关闭探针（stdin EOF）、存档错位/损坏拒绝、重启 GPU 像素逐字节一致、仅 p1 签名更新夜景和离线重启通过。本机证据 `build/windows/profiles/{3020f8ccf8d845d0bd60dc0836f6e0ae,e4df7eb8728a4cb18493c399968ef3b1}/profiles.json` 及同目录 PNG。

## 签名更新的本机 HTTP 调试

优先使用 HTTPS。对可信开发网络，可明确传入以 `http://` 开头的根地址；此时 `update-bundle.ps1` 和 `update-player.ps1` **每次调用**分别发出一次明文警告，不对每个块重复。两者仍拒绝重定向、凭证、查询串和片段，始终校验公钥签名和内容哈希。HTTPS 失败绝不尝试 HTTP；`-LoopbackCA` 仍限 `https://127.0.0.1`。明文会泄露请求和内容，签名不保证保密性或可用性，不能替代生产 TLS。

```powershell
# 终端 A，只公开签名发布目录中的白名单对象
pwsh -NoProfile -File tools/serve-feed.ps1 -Directory build/feed -Port 17840
# 终端 B，按实际公钥、ID、分组与私有缓存替换
pwsh -NoProfile -File tools/update-bundle.ps1 -UpdateUrl http://127.0.0.1:17840/ -PublicKey build/public.der -Cache build/local-check -ApplicationId com.neko233.samples.islands -AssetGroup night
```

`pwsh -NoProfile -File tools/test-bundle.ps1 -Stress` 在本机验证原回环 TLS 197 请求、明文 BE1/BE4 GET、每调用一次警告、错误公钥拒绝、指定 HTTPS 访问明文服务不回退。日志：`build/windows/profiles/http-stress.log`。本次脚本变更需重新构建才会进入旧 MSI；这里未替换已安装副本。独立联机工具见[本机双人房间](test-sync.md)。

## Windows 玩家日志

安装版工程使用 `%LOCALAPPDATA%/BlackEngine/Games/<applicationId>/logs`，不写入 BEP1 更新缓存。快捷方式和双开各沿用其隔离后的 LOCALAPPDATA，Live 使用会话根；非工程样例使用 `BlackEngine/Logs/Player`。只记录本地时间、进程、启动、WGL 设备、BE4 应用或重置、正常退出及错误码，不写项目内容、命令行和输入，不联网；性能采样专用版不写日志。

每次写入前，若将超过 5 MiB 或上次写入不在本地当天，则 player.log 转为 player.1.log，依次滚动，保留最新 7 份历史卷。目录链有重解析点、卷链接、权限不足或 writer.lock 争用时可能丢弃诊断，不阻塞渲染。日志不是不可抵赖审计或崩溃转储。

`pwsh -NoProfile -File tools/windows/test-logs.ps1 -Project build/islands -Other build/garden-v2`（先为两个不同工程执行 `Build -GraphicsBackend wgl`）。本机证据 `build/windows/logs/1ab4d004491b409aa6027328885f991a/`：真实 WGL 探针 15 次，种入 5,242,880 字节日志后逐字节核对换卷，调整旧卷 mtime 模拟 9 次跨日，归档 7 份顺序、应用及 p1/p2 隔离、锁冲突均通过。新编译的 3D/2D 参考项目亦各通过 75/60 组读回；未重装原测试 MSI。
