# BlackEngine Player：构建、复验与资源维护

**范围**：单场景原生玩家和浏览器玩家，非 Unity 兼容层。引擎逻辑在 Wang；平台宿主负责生命周期、输入、设备、GPU 与更新。尚不能将任意 Wang 工程和脚本无适配导出，也不是大型商业游戏实测。

## 原生引擎验证（独立于安装包）

在 Windows x64 上将 `WANG_EXE` 指向已重建的 Wang CLI，运行 `pwsh -NoProfile -File tools/be.ps1 test`。2026-12-13 直接运行 `pwsh -NoProfile -File scripts/test.ps1`，解释器 809/809，Cranelift 原生 809/809（116 文件、零 unsupported）。回归包含可按设备跳过的测试，所以还需执行 `pwsh -NoProfile -File scripts/verify-native-frame.ps1`，强制在真实 Vulkan 设备离屏绘制并回读，见 [视觉验收](visual-verification.md)。这两条命令不能代替 MSI、APK 或 iOS 实机验证。

## 持续帧采样

[帧预算](frame-budget.md)覆盖两款游戏和 Windows、MuMu、Edge 三个环境。包含一键复验、编译器前后分配对照、原始计时及画面一致性检查，不代表 Apple 实机或长时间运行无泄漏。

## Android 应用分包

`pwsh -NoProfile -File tools/player.ps1 android -Project build/garden-v2 -AppBundle` 选择 .aab 而非 .apk。只有 `-Bundle` 表示 BE4 更新，二者可组合。[分包构建与 MuMu 安装验证](android-app-bundle.md)。

## 最短入口

### 项目构建配置

源码版可在工程根目录保存 `build.profiles.json`。每个配置保存平台、图形后端、设计尺寸和模块裁切。可选 `assetGroup` 选择已有资源组，Android 的 `appBundle: true` 选择 AAB。省略资源组时采用工程的默认组。配置使用工程当前入口场景和应用标识。

```json
{
  "format": "be.build-profiles/1",
  "profiles": [
    {"id": "pc", "target": "windows", "renderer": "d3d12", "width": 1920, "height": 1080, "strip": "high"},
    {"id": "phone", "target": "android", "renderer": "auto", "width": 1080, "height": 1920, "appBundle": true}
  ]
}
```

```powershell
pwsh -NoProfile -File ./tools/build-profile.ps1 -Project ./MyGame
pwsh -NoProfile -File ./tools/build-profile.ps1 -Action Show -Project ./MyGame -Name pc
pwsh -NoProfile -File ./tools/build-profile.ps1 -Action Build -Project ./MyGame -Name pc
```

`List` 和 `Show` 只解析配置。`Build` 调用正常 Player 打包入口，默认写到 `dist/projects/<applicationId>/<target>/profiles/<id>/`。使用具体裁切等级的工程需先初始化 [模块清单](player-modules.md)。

使用 [项目身份](project-identity.md) 时，`-Project` 输出到 `dist/projects/<applicationId>/<target>/`。本文未指定 `-Project` 的命令和缓存路径属于独立的引擎示例，不是用户项目。

项目更新必须按[应用 ID 签名](project-signed-updates.md)。单通道发布传 `-ApplicationId`，整组发布首选 `-Project`。无域示例不能更新项目。

窗口默认 1920×1080 横屏。`-Portrait`、`-Device <id>`、`-Width` / `-Height`、`-IconSvg` 见 [显示与品牌资产](creator.md)。完整 [GPU 游戏工程](project-gameplay.md) 传 `-Project`；以下 `-Scene`/`-Graph` 只打包资源，不编译项目玩法。

可交互示例用 `-Graph assets/behavior.graph.json`，见[行为状态与热更](player-behavior.md)。同一场景使用多种贴图时，见[多层材质与热更](material-layers.md)，示例为 `-Graph assets/layers.graph.json`。统一入口支持 `-Graph assets/player.graph.json`，可选 `-AssetGroup main|quiet|night`（单选）。它替代 `-Scene`、`-Texture`、`-Audio`。查看 [资源组的预览、分发与复验](asset-graph.md)。下面仍列出独立资源方式。

在 BlackEngine 根目录使用 pwsh 7.5+。需要同级 Wang 仓库的 CLI（或设置 `WANG_EXE` 指向自己的 CLI）。开发机重建 Wang Cranelift 运行时需要 MSVC、Python、`pwsh -NoProfile -File scripts/build-aot-runtime.ps1`，再 `cargo build -p wang-cli`；玩家无需 Wang CLI。

```powershell
pwsh -NoProfile -File tools/player.ps1 windows -Audio assets/player.audio.json -Texture assets/player.texture.json -Scene assets/player.scene.json -VerifyInstall
pwsh -NoProfile -File tools/player.ps1 android -Audio assets/player.audio.json -Texture assets/player.texture.json -Scene assets/player.scene.json -VerifyInstall
pwsh -NoProfile -File tools/player.ps1 ios -Audio assets/player.audio.json -Texture assets/player.texture.json
pwsh -NoProfile -File tools/player.ps1 web -Audio assets/player.audio.json -Texture assets/player.texture.json
pwsh -NoProfile -File tools/test-player.ps1
```

也可通过 `pwsh -NoProfile -File tools/be-cli.ps1 player web` 调用。构建器在隔离临时目录写入校验后的数值常量与已知图元调用，生成临时 Wang 场景后交给各平台编译器，**不执行资产里的代码**。场景名只用于编辑，导出用稳定 ID。构建不会替换工作区源文件。旧版 `be.ps1 pack` 是离屏工具压缩包，不是玩家安装器。

| 产物 | 实现与复验 | 边界 |
|---|---|---|
| [Windows x64](windows-player.md) | 默认 [D3D12](windows-graphics.md)，WGL 可显式选择 | 使用 Wang Embed，在 Windows x64 验证 EXE 和 MSI |
| macOS arm64 | 原生 Metal、Wang Embed | 依赖锁定的 Metal 宿主，支持无贴图、无音频库的主场景 |
| Linux x64 | 原生 Vulkan、Wang Embed | X11／XWayland，支持带贴图的 3D 场景。用 `-PresentationUrl`、`-PresentationPublicKey` 和 `-PresentationChannel` 配置签名演出 |
| [Android](android-player.md) | APK 或 AAB，Wang Embed WBC、JNI + Vulkan 1.0，arm64-v8a/x86_64 | API 26 起，需 Vulkan 设备，真机验证待完成 |
| iOS arm64 | `BlackEngine-iOS.zip`，Wang Embed WBC、Swift UIScene、Metal、XcodeGen 描述 | 源码包需在 Apple Silicon Mac 构建及签名 |
| [Web](webgpu-web-validation.md) | `dist/web/index.html`，单线程 Wasm，优先 WebGPU，支持 WebGL2 | HTTP localhost 或 HTTPS；无 GPU 明确报错，不回退 Canvas2D |

### Linux 演出和呈现

有启用的首包后处理或签名演出频道时，Vulkan 使用可采样 RGBA8 场景颜色和深度目标。全屏 pass 应用后处理、字幕和淡出。数据版本切换无需重新编译着色器。签名频道使用系统 `libcrypto.so.3` 校验 P-256，`curl` 执行 HTTPS 下载。字幕按 `os.locale` 选择简中、繁中或英文，由随包 Wang 字体光栅器生成覆盖图。Enter、Backspace 和数字键用于发送演出信号。

默认向窗口管理器请求最大化，显式宽高优先。交换链和演出目标跟随实际客户区，FIFO 呈现跟随显示器。玩法和叙事继续使用固定 60 tick/s。`tools/linux/test-player.ps1` 复验基础和后处理着色器、场景及 gameplay WBC 的无窗口入口。`tools/linux/test-presentation-trust.ps1` 在 Linux 验证 OpenSSL 签名，并可在 Apple Silicon 上做同 ABI 互操作。

### iOS 接力

在装有 Xcode、XcodeGen 和 pwsh 的 Apple Silicon Mac 上解压。包内带有本次 Wang Release 对应的 iOS arm64 设备库、模拟器库和摘要清单。在 `project.yml` 中保留 arm64 目标并配置自己的签名与描述文件。运行 `xcodegen generate --spec project.yml` 生成 Xcode 工程。以下命令使用本机证书和调用者提供的团队 ID：

```powershell
pwsh -NoProfile -File ./archive.ps1 -Team $env:APPLE_TEAM_ID -ExportOptions ./ExportOptions.plist
```

iOS 源包锁定 Wang `v1.0.0` Embed ABI 2，带有编译器 SHA、tag commit、ABI 头文件及 arm64 device/simulator 静态库的独立摘要；`tools/ios/archive.ps1` 在包内用 device 库归档，不需兄弟仓源码。已从同一包编译 arm64 模拟器 app 和未签名 arm64 设备 IPA，最低系统版本为 iOS 16.0，实际链接 Metal。归档脚本还检查签名、团队、iPhoneOS、arm64 和资源摘要，输出 `archive-report.json`；签名归档与设备运行仍需验证。真机验收覆盖冷启动、后台恢复、断网和帧预算。

共享移动 WBC 入口目前没有 `project_texts` 和 `project_layout`；iOS 会明确记录该可选路径缺失，文字批次为空、安全区布局保持原值。其余玩法帧和精灵批次使用入口根上的 `project_*` WBC 包装函数。

## 只读一行就能改一个节点

模型示例用 `pwsh -NoProfile -File tools/read-scene.ps1 assets/models.scene.json -InspectModels` 定位网格，构建时传 `-Graph assets/models.graph.json`。模型、工程场景、含空物体或父子关系的场景均在构建期烘焙成 BE2，独立平铺纯图元场景保留原来的 Wang 生成入口。[导入范围和热重载验证](static-models.md)。

简单图元首选 [assets/player.scene.json](../assets/player.scene.json)。格式 `be.scene/1`：相机 eye/target/fov（度），太阳 direction/intensity/ambient，节点按数组顺序提交。每个几何节点有唯一非负整数 id、name、mesh（plane/cube/pyramid 或本地 .glb，后者可用 meshIndex 选网格，默认 0）、position、正 scale、可选 yaw（弧度）。带材质时必须设置 rgb（六位十六进制）；[移除材质](material-layers.md#移除材质)时只写 `"material":false` 代替材质字段。带材质时可用 `layer`（0..64）、`spin` 和 `tint` 分别设置贴图、旋转和接受 BE1 染色。几何节点 1 默认 1/true/true，其余 0/false/false；排序不改变绑定。改场景时无需阅读几何数组、打包脚本或大型生成物。定位节点示例：`rg '"id":2,' assets/player.scene.json`。

```powershell
pwsh -NoProfile -File tools/live-scene.ps1 -Launch -Texture assets/player.texture.json
pwsh -NoProfile -File tools/cook-scene.ps1 -Scene assets/player.scene.json -OutFile build/player.bemesh
```

首条在 Windows 启动隔离预览并监听保存，关闭玩家停止监听；仅作本地开发，不写已安装用户的签名缓存。按内容哈希去重、同目录临时文件替换；编辑中断保留上次成功结果。Windows 玩家每秒检查一次文件，变化后换 VBO。第二条只烘焙一次。编辑输入按节点可读，运行时只读紧凑数据；当前为整场景重烘焙和切换，不是节点增量补丁。预览目录在 `build/preview/`。场景、音频和贴图分别监听与替换，非法输入不会阻断其他通道。不包含脚本、多材质贴图集或远程可执行文件。

### 父子变换

在 `assets/main.scene` 中，`parent` 指向节点的稳定 ID，不是数组下标。省略或 null 表示根。以下 `nodes` 片段把顶点装饰放在底座的局部 +X 方向；底座先放大两倍，再绕 Y 正转 90°，所以装饰的世界中心为 `[4,0,-2]`：

```json
[
  {"id":0,"name":"base","mesh":"cube","rgb":"446677","position":[4,0,0],"scale":[2,1,2],"yaw":1.5707963267948966},
  {"id":2,"parent":0,"name":"tip","mesh":"pyramid","rgb":"FFCC44","position":[1,0,0],"scale":[0.5,1,0.5]}
]
```

先写父节点，再连续写完所有后代，最多 32 层父子连接。父节点的 X/Z 缩放须相等，子节点作为叶子可以不等。父子须绑定同一个 actor 且双方都不自转；几何节点 1 若要参与，须显式设 `"spin":false`。烘焙只继承位姿，不继承材质、染色等属性。失败不会覆盖上次成功的 BE2。这里描述的是场景编辑与烘焙，不是游戏运行时的动态层级。

读取工具默认保留局部坐标；仅诊断或烘焙用 `-WorldSpace`，不要将工具的归一化结果写回源文件。[范围与公式](interface-lock.md#471-bescene1-父子变换构建期)。在引擎根目录运行以下命令对比手写展平场景、GLB 混排、Live 单次烘焙和独立 Web 包资源。该测试还会在临时工程内签发 BE4，检查坏父级不能覆盖清单、移动父物体只重烘场景，以及离线恢复后子物体的网格数据。它不启动浏览器或验证 GPU。

```powershell
pwsh -NoProfile -File tools/test-scene-parents.ps1 -WebExport
```

### 空物体

将 `mesh` 设为 `"empty"` 可以在不绘制额外网格的情况下分组。以下 `nodes` 把立方体置于世界坐标 `[5,1,0]`，移动挂点即可整体调整后代：

```json
[
  {"id":1,"name":"挂点","mesh":"empty","position":[3,0,0],"scale":[2,1,2]},
  {"id":2,"parent":1,"name":"方块","mesh":"cube","rgb":"836FFF","position":[1,1,0],"scale":[1,1,1]}
]
```

空物体还可填写 yaw、parent、actor、active。即使 id 为 1 也不要写 material、rgb、layer、spin、tint 或 meshIndex。空物体的 actor 必须与直接相连的节点一致，不单独产生角色槽。读取工具保留挂点以便检查位姿，玩家只收到展平的网格；没有任何网格的草稿可读取，但无法构建或发布。

运行 `pwsh -NoProfile -File tools/test-empty-transforms.ps1 -WebExport`，对比独立图元、嵌套 GLB 和工程 Web 包的 BE2，检查签名热更仅重烘相关场景，以及非法草稿不覆盖上次产物。这是资源回读，不是设备验证。

### 层级启用状态

在上例的挂点上添加 `"active":false`，立方体也会从 Live、构建和签名热更产物中消失。删除这个字段或改成 `true` 即可恢复；每个后代原来的本地开关不变。请使用 JSON 布尔值，而不是 0、1、字符串或 null。这不同于编辑器临时隐藏，也不是玩家运行时开关。若场景没有其他有效网格，草稿仍可读取，但无法生成空的 BE2。

`read-scene.ps1` 读取时补齐本地 `active`（默认 true），计算整个父链的 `activeInHierarchy`，后者禁止写回源文件。禁用行仍须通过节点、层级和模型引用校验，GLB 文件不能删除；烘焙会检查所选网格布局，启用时再检查实际顶点与索引数据。不生成禁用网格的三角形、材质需求或角色绑定。

运行 `pwsh -NoProfile -File tools/test-scene-active.ps1 -WebExport` 对比删行前后的 BE2，验证 Live、独立和工程 Web 导出、BE4 增量签名与离线恢复。默认只读回资源；追加 `-WebGPU` 运行[硬件浏览器首帧对照](webgpu-web-validation.md#层级启用状态首帧对照)。

## 贴图：内置首启、编辑预览和线上覆盖

`-Texture` 可省略（白色 1×1，无细节）。传入时只在构建机需要 Node 22.15+，无 npm 依赖。四端使用烘焙后的 BTX1 单图或 BTX2 等尺寸数组；初次安装或未配置更新源均能显示内置贴图。BE3 替换整张图或数组；BE1 控制染色，BE2 控制几何和绑定。需要第 2 层及以上的场景仅允许 BE4 整组更新。没有远程资源时不在设备上解析 PNG、调色板或调用 Node。

- 手改 [player.texture.json](../assets/player.texture.json)：`palette` 用单个可见 ASCII 字符映射八位 RRGGBBAA；`rows` 每行等宽，从上到下。改一种颜色只需编辑一个键。
- 图像输入：非隔行 RGB8 / RGBA8 PNG；通道按原始字节读取，不做色彩管理或预乘。拒绝调色板 PNG、APNG、tRNS、CRC 错误和超限输入。每边 1..2048、文件不超过 32 MiB。采样使用线性过滤和重复寻址，不生成 mipmap。
- 预览：`live-scene.ps1` 支持同样的 `-Texture`。文件保存时仅重新烘焙发生变化的通道，保留未变的缓冲；修复错误再保存即可继续。这是独立通道模式；多层场景请使用 `live-graph.ps1`。

```powershell
pwsh -NoProfile -File tools/cook-texture.ps1 -Texture assets/player.texture.json -OutFile build/player.betex
node --test tools/texture-import.test.mjs
# 构建并安装上述四个目标后，对比 Windows PE 资源、APK、iOS 源码包、Web 和 Windows 安装目录
pwsh -NoProfile -File tools/verify-player-texture.ps1 -Installed
```

## 音效：一行一个稳定 ID

传入 `-Audio assets/player.audio.json`，或直接用一段 WAV 作为音效 1。不指定时默认静音。点击或轻触触发 1；有行为表时按主操作跳转，未绑定行为表时保持各平台原有动作。次要操作（各平台见上表链接）触发 2。没有对应音效则不发声。不自动播放，不调整系统音量。

```json
{
  "format": "be.audio/1",
  "clips": [
    {"id":1,"name":"tap","tones":[[587,42,3500],[880,82,2600]]},
    {"id":2,"name":"back","wav":"sounds/back.wav"}
  ]
}
```

- 一份清单 1–64 条，首个 ID 必须为 1，之后严格递增至 65535，可留空号。可选 name 仅供人读。每条任选 tones 或 wav。更改音色不改 ID。
- tones 为 1–128 段顺序正弦波，每段三个整数：频率 20–20000 Hz、时长 1–10000 ms、峰值 0–32767，4 ms 起音、6 ms 释放。WAV 为 48 kHz PCM16，单声道复制到左右、双声道原样；路径从 JSON 所在目录起用正斜杠，不允许上跳或链接。
- 单条最多 10 秒，整个 BAK1 文件最多 6 MiB，无压缩。只在开发机用 Node 22.15+ 烘焙。Windows 预览分别跟踪 JSON 和所引用 WAV 的长度、修改时间，替换整个音频库，不重启玩家。坏输入保留上一版。适用于短音效，不提供长曲流式解码。
- 设备层直接使用 XAudio2、AudioTrack、Web Audio 或导出工程中的 AVAudioEngine。已播放的声部持有旧样本，下一次触发使用新库；挂起会停止播放。Wang 自身的单声道定点混音器另有 [AudioReplaceClip](interface-lock.md)，不经过该双声道文件解码路径。

```powershell
pwsh -NoProfile -File tools/cook-audio.ps1 -Audio assets/player.audio.json -OutFile build/player.beaudio
pwsh -NoProfile -File tools/live-scene.ps1 -Launch -Texture assets/player.texture.json -Audio assets/player.audio.json
node --test tools/audio-import.test.mjs
pwsh -NoProfile -File tools/verify-player-texture.ps1 -Installed -Audio assets/player.audio.json
```

实测：示例重烘焙后与两份 EXE、APK、Web 及 iOS 工程资源一致，53020 字节，SHA-256 `09FFF018088CD378964256358AB79319C3956A8C799E0533788C6B3D14B48D9A`。安装版 Windows、MuMu 开发包及 Edge 均验证了换包时旧声部与新声部并存。探针以应用内零增益提交，未验证外放听感。详见 `build/windows/verify-audio.log`、`build/android-update/live.log`、`build/web/web-audio.json`。

## 签名发布与缓存

整组切换推荐 [BE4 目录、分块续传与灰度](bundles.md)。下面为独立更新模式，四个通道按各自的版本生效，不提供跨通道一致性。

参考 [YooAsset 3.0.7](https://github.com/tuyoogame/YooAsset/releases/tag/3.0.7) 的版本、清单、资源下载和缓存校验流程；不是 YooAsset 解析器。以下示例仅在本地创建一次性测试密钥，不输出私钥。实际发行应由受控签名服务提供稳定的 P-256 签名句柄，公钥通过独立可信渠道分发。

```powershell
$key = [Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
$dir = New-Item -ItemType Directory -Path ("build/feed-" + [guid]::NewGuid())
try {
    [IO.File]::WriteAllBytes("$dir/public.der", $key.ExportSubjectPublicKeyInfo())
    & ./tools/publish-player.ps1 -Signer $key -Version 1 -Rgb 42C8F1 -OutDir $dir
    & ./tools/publish-player.ps1 -Signer $key -Version 1 -Mesh build/player.bemesh -OutDir $dir
    & ./tools/publish-player.ps1 -Signer $key -Version 1 -Texture build/player.betex -OutDir $dir
    & ./tools/publish-player.ps1 -Signer $key -Version 1 -Audio build/player.beaudio -OutDir $dir
    & ./tools/update-player.ps1 -SourceDir $dir -PublicKey "$dir/public.der" -Cache "$dir/test-cache" -Audio
    & ./tools/update-player.ps1 -SourceDir $dir -PublicKey "$dir/public.der" -Cache "$dir/test-cache" -Scene
    & ./tools/update-player.ps1 -SourceDir $dir -PublicKey "$dir/public.der" -Cache "$dir/test-cache" -Texture
} finally { $key.Dispose() }
```

只上传哈希命名的资源和清单，先传资源再发布清单；不要上传缓存、锁文件或密钥。补丁来源仅限受信任签名人：

- BE1：`manifest.txt` → `<sha256>.rgb`，3 字节，覆盖所有 `tint:true` 节点的底色，行为表显式指定的 `rgb` 优先。
- BE2：`scene.txt` → `<sha256>.bemesh`，详见 [ABI](interface-lock.md)。覆盖几何、相机、光照及可选行为表；匹配机器键和当前状态 ID 时保留计时与相位，不抹掉独立的 BE1。
- BE3：`texture.txt` → `<sha256>.betex`，每次只上传校验通过的新贴图。
- BE5：`audio.txt` → `<sha256>.beaudio`，Windows 更新器用 `-Audio`，独立记录为 `accepted.be5`，派生预览文件为 `active.beaudio`。
- 每个清单为无换行 ASCII `通道:正整数版本:小写SHA256:Base64签名`。签名前三段，P-256 / SHA-256 / IEEE P1363，独立递增版本上限 2147483647。回滚发布要以更高版本重新签旧内容。
- Android/iOS/Web 打包时附 `-UpdateUrl https://assets.example.org/game -PublicKey path/to/public.der` 开启；默认不访问更新源。Windows 由安装目录内 `update-player.ps1` 显式取数，传相同参数（BE2 另加 `-Scene`；BE3 另加 `-Texture`），`-Offline` 可复验并恢复已签记录。桌面本地可写覆盖仅供可信用户，不是防本地篡改的封闭环境。
- 独立通道不做整组分块、灰度和跨资产事务。公网服务和密钥轮换未验收。不要混用不同应用的签名密钥、缓存或版本空间。

## 证据边界（2026-12-12）

以下为单图阶段记录，构建目录会随重测更新。双层示例数据以[材质验证](material-layers.md)为准。

| 入口 | 观测 | 原始记录（本机、未提交） |
|---|---|---|
| Windows 安装目录 | RTX 5070 Ti，320×180 隐藏验证窗口，BE4 v2 的 120 帧 492 ms，非屏幕刷新率 | `build/windows/installed/frames.json`、`install.log`、`base.png`、`cooked.png` |
| MuMu Android 15 x86_64 | 2560×1440，冷启动 171 ms，120 帧的平均提交间隔 16.529 ms，PSS 24432 KiB | `build/android-validation/report.json`、`mumu.png` |
| Android 隔离开发包 | 运行中 32→26 三角形，透明图与棋盘图切换、坏包拒绝、撤掉源后冷启恢复 | `build/android-update/live.log`、`offline.log` |
| Edge / WebGPU | NVIDIA 非回退适配器，1280×720，720 次提交 / 2995.9 ms；65,536 三角形仅验证传输边界 | `build/web/webgpu.png`、`webgpu-scene.png`、`webgpu-texture.json` |

各项计时口径不同，不作跨端跑分。以上均非正式发布签名、长期压测或全面引擎兼容性结论。

### 资源包元数据

`src/tools/PackageManager.wang` 读写资源清单和锁文件统一走 Wang 的 `fs` 包；Windows 原生编译需使用已接通 `Json.Has` 嵌套路径和 `Json.Remove` 的 CLI（修改 AOT 运行时后先重建 runtime 对象及 CLI）。复验命令：`wang test tests/PackageManager.test.wang` 和同一命令加 `--native`。两端各 8 项通过，覆盖磁盘重读，不含 git clone、下载或跨包依赖解析。

本轮双层包校验见[材质验证](material-layers.md)。单图历史对照：`tools/verify-player-texture.ps1 -Installed` 从示例重烘焙，与 PE、安装目录 EXE、APK、iOS 源包和 Web 比对，BTX1 均为 268 字节，SHA-256 为 `0BA9FBBCF04BD11304FF6BD04ED24EEAA0DED93504222FDAC2DA2A811321A336`。这项验证只证明打包字节一致，不代表 Swift/Metal 已编译。

## 浏览器和移动端图形选择

浏览器默认优先 WebGPU，适配器、设备或画布初始化失败后尝试 WebGL2。用 `?graphics=webgl2` 跳过 WebGPU，或用 `?graphics=webgpu` 禁止回退。可从 canvas.dataset.graphics、graphicsFallback、state 读取实际结果。内容校验错误、运行中设备丢失会停止并报告。macOS 原生 Player 使用 Metal，浏览器构建使用 Web 入口。iOS 回退网页方案已随 C++ emitter 退役移除；模拟器验收使用 `BlackEngine-iOS.zip` 经 `tools/ios/build-sim.ps1` 构建的 `.app`（不是 `.ipa`），微信参见[原生小游戏](mini-games.md)。

以下命令在已安装 Playwright Core 和 Chromium 的机器上离线运行。可设置 PLAYWRIGHT_CORE 指向本地模块。传入可信的已导出工程目录和全新的截图目录。每个工程验证默认启动和禁用 WebGPU 后启动两次，检查输入后的 playing 状态。该脚本使用 SwiftShader。

```powershell
. ./scripts/guard.ps1
Invoke-BeProcess (Get-Command node.exe).Source @('web/export-smoke.mjs','build/new-proof','build/export-2d','build/export-3d') 115
```
