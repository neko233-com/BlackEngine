# 微信、抖音小游戏：导出本地工程

选择 **demo2d / gameplay** 工程，不是只含场景数据的示例。准备 pwsh 7.5+、Node 22+、Wang CLI 和 Emscripten（可用已有 `web/setup-emsdk.ps1` 安装的 4.0.23，也可将 `BE_EMXX` 指向可信的 em++）。只构建自己信任的 Wang 源码。

```powershell
pwsh -NoProfile -File tools/templates.ps1 -Action Create -Id demo2d -ScenePreset gameplay -Project "$pwd/build/island"
pwsh -NoProfile -File tools/mini-game.ps1 -Project "$pwd/build/island" -Platform wechat
pwsh -NoProfile -File tools/mini-game.ps1 -Project "$pwd/build/island" -Platform douyin
```

每次在项目的 `build/<平台>-<唯一标识>` 下生成新目录。也可传 `-OutDir` 指定全新的输出目录，父目录需存在；项目内只允许输出到 `build/` 下。返回 JSON 的 `output` 是要导入的目录，`bytes` 为文件总字节数，`sha256` 是按检查器顺序计算的路径、长度和文件内容摘要，不是签名。构建失败不会替换原有导出。

- 微信开发者工具：选择小游戏导入，指向含 `project.config.json` 的输出根目录。使用 [微信官方小游戏示例的工程类型](https://github.com/wechat-miniprogram/minigame-demo/blob/master/project.config.json) 和 [game.json 布局](https://github.com/wechat-miniprogram/minigame-demo/blob/master/miniprogram/game.json)。
- 抖音开发者工具：选择小游戏导入，同样选择输出根目录。文件与启动约定见[抖音小游戏开发指南](https://developer.open-douyin.com/docs/resource/zh-CN/mini-game/develop/guide/dev-guide/bytedance-mini-game)，方向见[小游戏配置](https://developer.open-douyin.com/docs/resource/zh-CN/mini-game/develop/framework/mini-game-configuration)。
- 需要绑定真实账号时，导出时传对应平台的 `-AppId`，或在工程根目录创建 `minigame.settings.json`。旧的 `{"wechat":"wx…","douyin":"tt…"}` 字符串写法继续有效；新写法按平台放独立对象，见下节。不要填密钥。重复键、未知键、格式不符或命令行与文件冲突会拒绝。只校验格式，不代表平台授权。BlackEngine 的反向域名 `applicationId` 不是 AppID。未配置时省略 `appid`，返回 `localOnly:true`，仅供本地开发；若 IDE 要求登录或选择 AppID，请用本人的平台账号完成。工具不登录、不上传、不提审。

## 同一平台使用多个 AppID

为每个 AppID 在项目的 `config/minigame/wechat/` 下保存一份独立 JSON。举例，创建 `studio.json` 和 `partner.json`，每份文件只含一个 `wechat` 字段。使用下方配置时将示例 ID 改为相应账号的小游戏 AppID。

```json
{"wechat":{"appid":"wx0123456789abcdef","title":"小岛","orientation":"portrait","backend":"webgl2"}}
```

```powershell
pwsh -NoProfile -File tools/mini-game.ps1 -Project $project -Platform wechat -Profile studio
pwsh -NoProfile -File tools/mini-game.ps1 -Project $project -Platform wechat -Profile partner
```

名称以小写字母开头，最多 48 个字符，后续可用小写字母、数字、下划线和短横线。指定名称时只读取该文件，缺失、链接、重复键、跨平台字段或命令行 AppID 冲突都会报错。不传 `-Profile` 时继续使用根目录的 `minigame.settings.json`。抖音配置存放在 `config/minigame/douyin/`。每次导出到新目录，命名的 2D 配置分别写入 `assets/asset-plan.<平台>-<名称>.json` 和 `.local-cdn-server-<平台>-<名称>`。项目的原生 `applicationId` 保持原值。

## 微信 3D 绘制指令接口

接入此接口的 `demo3d` 工程可以用 `-DisplayPack <暂存目录>` 和同一套命名配置导出。项目构建工具先运行 `tools/wechat-wang.ps1 -Source <入口> -Stage <暂存目录>`，再准备 `display.wasm` 和 `pack/`。导出工具只读取产物。普通 3D 工程需先适配下列接口。

- Wang 入口导出 `Boot(lang)`、`Input(player, kind, id, x, y)` 和 `Present(player, ticks, keys)`。玩家提供 `ops`、`s.poses` 和 `labels`。运行时从固定版本的 Wang 源码在临时目录编译，与 Editor 一起锁定 Wang 1.0.10。模块安装时校验整份字节码和栈图，复用只读模块，逐次检查入参。拒绝未完整编译的入口。
- 渲染模块导出 `memory`、`_initialize`、`receive`、`render`、`warm`，导入接口见 `minigame/display/runtime.js` 和 `webgl.js`。帧数据为 4 个小端 u32，依次记录绘制数值个数、姿态数值个数、文本条数和保留位。两组数值用 f64，每条 UTF-8 文本以 u32 字节长度开头。
- `pack/` 存放 `textures`、`audio`、`worlds`、资源文件、`shaders/uniforms` 及 GLSL ES 3.00 源码。WebGL2 使用设备像素，触摸坐标按同一视口转换。资源随包提供，大文件独立无损切片，导出和 IDE 检查都会解压并核对摘要。启动时加载所有资源分包。
- `subpackages.prefetch` 启用时，加载期间并行发起着色器链接、分包读取和本地音效解码，按真实顶点布局预热图形管线。项目可提供 Wang 的 `DisplayPreview(lang, phase)`，用独立玩家生成阶段 1 和 2 的绘制列表。渲染模块通过 `prepared()` 通知初始资源就绪，`render(width, height, phase)` 必须在预热时抑制声音，实时帧的阶段为 0。预热后在同一任务内重绘初始页面。
- 多场景项目可导出 `prepareRoutes()`，每次发起一组异步读取或安装一份已读资源，完成时返回 0。导出 `releaseIdleRoutes()` 后，微信内存告警会触发非当前场景资源回收。WebGL2 支持同步对象时最多允许两帧排队，等待期间不阻塞输入，恢复后按经过时间推进固定步长。
- 对刚构建的可信工程运行 `node minigame/tests/display-host.mjs <导出目录> <sha256>` 检查单线程调度、资源与微信接口。此测试使用无画面的绘制接收器。实际画面需要在微信开发者工具或设备上验证。

## 平台打包配置（minigame.settings.json）

文件不超过 8 KiB，支持 UTF-8 JSON；每个平台键（`wechat`、`douyin`）的值可以是 AppID 字符串，也可以是对象。对象字段按平台白名单校验，输出到 `project.config.json`、`game.json` 和入口 `config.ui`；命令行 `-AppId`、`-GraphicsBackend` 与文件冲突时直接报错，未写时用命令行值或平台默认值。

| 字段 | 平台 | 说明 |
| --- | --- | --- |
| `appid` | 两者 | 微信 `wx` + 16 位十六进制；抖音 `tt` + 16..32 位字母数字 |
| `title` | 两者 | 覆盖 `project.config.json` 的 `projectname`，最长 80 字符 |
| `backend` | 两者 | 微信 `auto`（默认）/`metal`/`webgpu`/`webgl2`；抖音只允许 `webgpu`。`metal` 仅微信 iOS 高性能+/团结原生 Metal 桥可用；无桥时 `auto`/`metal` 回退 WebGPU |
| `orientation` | 两者 | 写入 `game.json.deviceOrientation`；默认按设计分辨率横竖自动选择。微信支持 `landscape`/`portrait`/`landscapeLeft`/`landscapeRight`，抖音支持 `landscape`/`portrait` |
| `showStatusBar`、`resizable` | 两者 | 布尔值，写入 `game.json`；不写则不输出 |
| `networkTimeout` | 两者 | `request`/`connectSocket`/`uploadFile`/`downloadFile`，整数 1..600000（毫秒） |
| `projectConfig` | 仅微信 | `libVersion`（字母数字点线，1..32 位）与 `setting` 布尔白名单：`es6`（默认 false）、`enhance`、`postcss`、`minified`、`urlCheck`、`uglifyFileName`、`compileHotReLoad`、`uploadWithSourceMap`、`ignoreUploadUnusedFiles`、`checkInvalidKey`、`lazyloadPlaceholderEnable` |
| `hd` | 两者 | 布尔值，默认 `true`；`false` 时跳过 `assets/hd/mini` 且不打包 HD 层 |
| `hdResidentLayers` | 两者 | 可选整数 1–64（且≤真实 cooked HD 层数），限制物理纹理数组常驻层；必须启用 HD 并显式选 `webgl2` / `webgpu`（抖音仅 WebGPU）。缺省保持原全层数组。仅 canonical `tools/mini-game.ps1` 配置路径，旧 Editor MiniExport 未接入。 |
| `ui` | 两者 | 运行时输入/触摸策略，写入 `game.js` 的 `config.ui` |
| `remote` | 两者 | 可选 CDN 配置 `{baseUrl:"https://...",cache:boolean,assets:["atlas"\|"audio"\|"hd"]}`；`baseUrl` 必须为不带查询/片段的 https 地址（本地联调可显式使用 `http://127.0.0.1` / `localhost` / `[::1]` 回环地址），默认缓存并搬运三类资源 |
| `devServer` | 两者 | 本地联调开关：`true`/`false` 或 `{enabled:boolean,port:1024..65535}`；启用后要求已配置 `remote`，导出时把 CDN 地址改写为 `http://127.0.0.1:<port>` 且 `cache:false`，并自动启动内置 CDN 服务器托管 `<项目>/.local-cdn-server`（导出时从 `<输出>/remote` 同步），详见 [hot-server.md](hot-server.md) |
| `subpackages` | 两者 | 分包策略：`"auto"`（默认）、`"off"`，或对象 `{mode:"auto"\|"off",loading:"lazy"\|"eager",prefetch:boolean,independent:boolean,mainLimitMB,totalLimitMB,packageLimitMB,maxPackages}`；不得高于平台硬限 |

`ui` 当前支持 `input: "touch"` 与 `touch` 策略：`tap`（轻点映射确认键 J）、`drag`（按住拖动映射方向键）、`menu`（右上角保留 G 菜单）、`choice`（`thirds` 按屏幕左中右映射 J/K/L，或 `off` 关闭）、`zones`（1..8 个归一化触控区域 `{key,x,y,w,h,label?}`，坐标 0..1 且不越界）。`key` 取 `J/K/L/G/U` 或 `left/right/up/down`；命中区域时按下并保持对应键位，结束释放，不触发普通轻点。多指可同时按住多个区域。

```json
{
  "wechat": {
    "title": "中国式互联网公司",
    "backend": "auto",
    "orientation": "landscape",
    "showStatusBar": false,
    "resizable": false,
    "hd": true,
    "subpackages": { "mode": "auto", "loading": "lazy", "prefetch": true, "independent": false },
    "ui": {
      "input": "touch",
      "touch": {
        "tap": true, "drag": true, "menu": true, "choice": "thirds",
        "zones": [{"key": "K", "x": 0.75, "y": 0.72, "w": 0.12, "h": 0.12, "label": "返回"}]
      }
    },
    "projectConfig": {
      "libVersion": "3.8.10",
      "setting": {"es6": false, "enhance": true, "minified": true, "urlCheck": false}
    }
  },
  "douyin": {
    "title": "中国式互联网公司",
    "backend": "webgpu",
    "orientation": "landscape",
    "showStatusBar": false,
    "hd": true
  }
}
```

`zones` 坐标相对实际绘制视口（已扣除黑边）；右上角 `u >= 0.86 && v <= 0.14` 在 `menu: true` 时优先作为 G 菜单。`inspect` 会逐字节重建 `project.config.json`、`game.json` 与入口配置，任何未支持的手写键都会被视为包配置不匹配。

## 分包（普通分包，按需加载）

微信小游戏限制主包 ≤ 4 MB、总包 ≤ 30 MB；抖音主包 ≤ 4 MB、总包 ≤ 20 MB。`subpackages` 默认 `{mode:"auto",loading:"lazy",prefetch:true,independent:false}`：

- 主包不超过限制时保持旧的单包布局，不生成分包。
- 主包超限且 `mode: "auto"` 时，先把可选资源（音效、HD 层）移出主包；如果主包仍超限，再按文件从大到小移出核心文件（`gameplay.js`、`atlasBytes`、`atlas`）。因此小图集、场景、运行时尽量留在主包，`gameplay.js` 单独进分包，避免把核心文件和可选资源混装。
- 移出的文件按大小降序 FFD 装箱到 `pkg1..pkgN`，默认每包目标 4 MB；不超过配置的 `mainLimitMB` / `totalLimitMB` / `packageLimitMB` / `maxPackages`，也不得超过平台硬限（微信 4/30/30，抖音 4/20/20，包数上限 64，默认 16）。
- 产物在 `game.json` 写入 `subpackages: [{name:"pkgN",root:"pkgN/"}]`；入口 `config` 的 `atlas`、`atlasBytes`、`audio[id]`、`hd.files` 与 `gameplay` 路径同步改写为 `pkgN/...`，并写入 `config.subpackages: {core:[包含 gameplay/atlas 的包],loading,prefetch}`。
- `game.js` 自动生成加载器：带 `wx/tt.showLoading` 遮罩、`loadSubpackage` 失败重试 1 次、未知包拒绝、`hide()` 幂等；宿主没有 `loadSubpackage`（旧基础库整包兼容）时直接 resolve。`loading:"lazy"` 只先加载核心包再 `require` 分包内的 `gameplay.js`；`loading:"eager"` 先加载全部分包再启动。首帧真正绘制后才隐藏加载遮罩。
- 运行时按需加载：启动只读主包/核心包里的图集；HD 层在首次用到的帧前按 `hd.files` 所属包 `loadSubpackage` 并上传，加载完成前不绘制缺层帧（不闪黑/不画错层），之后逐帧预热剩余层；音效在首次播放前加载所属包。`prefetch:false` 关闭首帧后的后台预取，完全按需；默认首帧后以并发 2 预取其余包。
- `mode: "off"` 且主包超限、总包超限、包数超限或单文件超过 `packageLimitMB` 时导出直接报错，不写产物。`inspect` 会解析 `game.json.subpackages`，校验入口路径前缀、文件树、核心包列表与各包/主包大小。
- 独立分包：`independent: true` 会在 `indep/` 生成完整可独立启动的副本（自有 `game.js`、运行时、gameplay、本地场景/图集/音效/HD），并在 `game.json.subpackages` 末尾追加 `{name:"indep",root:"indep/",independent:true}`；启动路径进入 `indep/` 时不依赖主包或普通分包。独立副本硬限 4 MB（平台官方限制），本地总资源超限时导出直接拒绝，此时可把 `atlas`/`audio`/`hd` 配到 `remote` 缩小本地包再开启。`inspect` 会校验独立入口配置、文件树、4 MB 上限，以及每个文件与主包/普通分包同源字节一致。
- 远程 CDN：`remote` 将选定资源移到输出根目录的 `remote/` 并改写入口路径为 `remote/...`，同时在 `config.remote` 写入 `{baseUrl,cache,assets}`；`project.config.json` 通过 `packOptions.ignore` 忽略 `remote/`，不计入本地包限额与 16 MiB 预算，需自行把 `remote/` 内容上传到 `baseUrl` 对应的 CDN 目录（URL = `baseUrl + 去掉 remote/ 前缀的路径`）。运行时用 `wx/tt.downloadFile`（15 秒超时、失败重试 1 次、并发去重）下载；`cache: true` 时断言存在并缓存到 `USER_DATA_PATH`，音效/HD 仍按需触发，图集在启动阶段下载，失败会显示原生加载遮罩/错误弹窗。远程只搬运资源，不下载或执行远程代码。独立分包内的远程资源仍共享 CDN 路径。微信代码包后缀白名单仍生效（HD 只用 PNG/JPEG）。
- 本地热更与 CDN 验证：引擎内置 `tools/hot-server.ps1` / `tools/be.ps1 serve`，可单挂或同时挂载热更 feed 与 CDN 资源目录，支持 MIME/CORS/缓存头/ETag/HTTPS；小游戏可在 `minigame.settings.json` 设 `devServer: {enabled:true,port:6570}` 或导出时加 `-Serve [-ServePort N]`，导出包自动把 `remote.baseUrl` 指向 `http://127.0.0.1:<port>`（仅回环开发特例、强制 `cache:false`）并启动服务器托管 `<项目>/.local-cdn-server`（导出时从 `<输出>/remote` 同步）。发布前关闭 `devServer` 并恢复 HTTPS CDN。详见 [hot-server.md](hot-server.md)。

## 微信开发者工具：检查与打开

`mini-game.ps1` 只导出。只对自己刚构建的可信包使用下面的独立命令。默认仅检查，`-Open` 支持 Windows 和 macOS。macOS 可省略 `-Cli`，默认使用 `/Applications/wechatwebdevtools.app/Contents/MacOS/cli`。已配置 AppID 时可省略 `-AppId $appId`，命名配置传 `-Profile <名称>`。

```powershell
$pkg = pwsh -NoProfile -File tools/mini-game.ps1 -Project $project -Platform wechat -AppId $appId | ConvertFrom-Json
if ($LASTEXITCODE) { throw 'Export failed' }
pwsh -NoProfile -File tools/wechat-ide.ps1 -Export $pkg.output -Sha256 $pkg.sha256
if ($LASTEXITCODE) { throw 'Preflight failed' }
pwsh -NoProfile -File tools/wechat-ide.ps1 -Export $pkg.output -Sha256 $pkg.sha256 -Open -Cli 'C:\IDE\微信web开发者工具\cli.bat'
```

- CLI 必须指向本机可信安装目录。先在 IDE 手动登录。不要传 MCP 令牌或上传密钥。脚本只调用 `islogin` 和 `open`，不登录、不上传、不改开发者工具的安全设置。`service-port-disabled` 表示 IDE 的「设置 → 安全设置 → 服务端口」未开启，可以手工导入项目。
- `local-only` 没有 AppID，不能自动打开；`configured` 只说明配置格式正确。实测本机 CLI 即使返回退出码 0，也可能打印 AppID 错误（code 10）。脚本按输出分类，失败时不回显原始信息。若报 `appid-rejected`，核对小游戏类型、账号权限和 AppID，重新导出。
- `open-requested` 仅代表 CLI 确认请求，不代表设备成功渲染。仍需检查 IDE、真机首帧和交互。SHA256 比对只防导出后文件变化，不认证来源；不要从陌生包重新计算摘要来放行。IDE 添加私有配置后请重新导出，不删用户配置。
- 离线回归：对未绑定 AppID 的全新微信包运行 `pwsh -NoProfile -File tools/test-wechat-ide.ps1 -Export $pkg.output`。

## 打包内容与限制

当前小游戏导出使用 `wang_run_bundle` / wang-embed 宿主与 `BE-GAME/1` + `BE-SPRITES/1` 协议，输入带持久化在 wasm 内存 FS；历史 C++ emitter/Emscripten WASM=0 链路已退役。输出不含 HTML、WebView 或浏览器加载器。入口 `game.js` 按平台使用 wx 或 tt，在小游戏的首个屏幕 Canvas 上渲染。

微信默认导出 `backend: "auto"`。启动时依次探测 `getGPU()`、`gpu` 和宿主提供的 `navigator.gpu`，申请适配器、设备和 WGSL 管线。WebGPU 初始化失败会记录原因并尝试同一画布的 WebGL2。若宿主在 WebGPU 配置失败后锁定画布，重导时传 `-GraphicsBackend webgl2` 可直接启动 WebGL2。显式传 `webgpu` 或 `webgl2` 时只用指定后端。抖音仅允许 WebGPU。所有模式均不使用 WebGL 1。

[微信小游戏 iOS Metal 接入说明](https://gitee.com/wechat-minigame/minigame-transform/blob/main/Design/iOSMetal.md)限定团结引擎及 iOS 高性能+ 模式。`minigame/runtime/backend_policy.js` 已落地与团结引擎一致的多后端策略：

| 平台与系统 | `auto` 顺序 | 显式策略 |
| --- | --- | --- |
| 微信 iOS | `metal → webgpu → webgl2` | `metal` 仅 `metal → webgpu`；`webgpu` 仅 WebGPU；`webgl2` 仅 WebGL2 |
| 微信 Android | `webgpu → webgl2` | `webgpu` / `webgl2`；拒绝 `metal` |
| 抖音 | `webgpu` | 只允许 `webgpu` |

宿主通过 `probeWeChatHost` 暴露 `getMetalContext` / `createMetalContext` / `getNativeMetalDevice` 时才会认定直接 Metal 桥存在；否则记录 `native Metal bridge unavailable` 并回退 WebGPU。`GameGlobal.BlackEngine.stats()` 记录所选 `backend`、`directMetal` 和 `fallbackReason`。当前独立 JS 宿主不能验证真实微信 iOS Metal 设备，原生 iOS 应用的 Metal 渲染仍与微信小游戏分开验收；不要把浏览器 WebGPU 或内部 Metal 实现的 WebGPU 当成直接 Metal 接口。

启动失败查 `GameGlobal.BlackEngineError`。成功后在开发者工具控制台查看 `GameGlobal.BlackEngine.stats()` 的 `requested`、实际 `backend`、`fallbackReason`、`gpu.source`、`gpu.draws` 和 `gpu.uploads`。运行中设备丢失会停止帧循环并释放资源，查看 `failure` 后重启游戏。

- 可选 [后处理](windows-post-volume.md)从 `assets/post.json` 读取，构建时固定。仅作用于实际画面；旋屏重新计算暗角中心，辉光采样不越过黑边。关闭时不分配中间纹理。查看 `GameGlobal.BlackEngine.stats().gpu.postDraws` 核对累计提交；它不是 GPU 完成时间。
- 读取 `game.settings.json` 中的分辨率、速度与日夜调色板。两个资源组都必须绑定 `assets/main.scene` 才能切换。校验后的场景随包写成 `assets/main.scene.json`；画面由 Wang 项目的精灵批次生成，并不把场景里的 3D 网格转换成精灵。
- 只带选中组的 512×512 图集和可选的本地音效。BTX1 同时写出 RGBA8 原始数据（1 MiB，直接上传）和 PNG（仅供没有文件系统接口的宿主）；检查器逐字节比对像素。二进制读取失败不静默换图。BAK1 的每个 cue 保留编号，写为 48 kHz 立体声 PCM16 WAV。音频格式能否在特定客户端播放需实测。

### 高清图层（tile >= 4096）

使用 `assets/hd/hd.bin`（HDA1，整屏 RGBA 分层）的项目需要一份预先烘好的小游戏 HD 包：`assets/hd/mini/manifest.json`（`format:"be.hdmini/1"`，`width`、`height`、`layers`、`files`）和按层编号的 `0.png|jpg …`。推荐 1280×720：透明层（立绘/UI）存 PNG，整屏不透明层存 JPEG，30 层约 7.5 MB。

- 不直接打包 250 MB 原始 RGBA，也不使用 `.webp`：微信代码包后缀白名单不含 webp，且真机 `wx.createImage` 对本地 webp 解码不可靠，只用白名单内的 PNG/JPEG。
- 导出时 `mini-game.ps1` 把 `assets/hd/mini/` 复制进包的 `assets/hd/`，`game.js` 的 `config.hd` 列出各层路径；若工程存在 `assets/hd/hd.bin` 却没有烘焙包，导出直接报错，不再生成缺图的黑屏包。
- 运行时协议与 WGL/Vulkan/Metal 一致：`tile >= 4096` 取第 `tile - 4096` 层，线性过滤另存一张 `TEXTURE_2D_ARRAY`（`hdMap`，WebGL2 `texImage3D` 先分配空层 + 按需 `texSubImage3D`；WebGPU 按需 `copyExternalImageToTexture`/`writeTexture` 写数组层），最多 64 层、单边 8..4096。没有 HD 包时绑定 1×1 白色占位层，着色器与旧包不变。
- 微信 WebGL2 渲染兜底：精灵/粒子顶点着色器不再对常量数组做动态下标，HD 采样用 `textureLod(...,0.0)`；HD 层或图集直接用 `Image` 上传失败时，自动用 2D 离屏 Canvas `drawImage`+`getImageData` 解码为 RGBA 字节再上传（`wx.createOffscreenCanvas`，缺失时回退离屏 `createCanvas`）；窗口信息读取 `getWindowInfo` 失败回退 `getSystemInfoSync`；加载期间显示原生 `showLoading` 并在首帧后隐藏。
- 可选常驻层模式：项目 profile 例 `"backend":"webgl2","hd":true,"hdResidentLayers":2`，真实 cooked 3 层时主包及独立包入口均输出 `config.hd.residentLayers:2`，以 2 个物理 slice 复用逻辑层；当前帧所需层不能被逐出，超容量显式停帧，不隐式回退 backend。后台 HD warming 在此模式关闭，按需加载且新映射仅在全成功后可绘制。旧默认不变。改变容量需完整重导出，assets-only 热更不改 runtime config，远程资产归档内容不变。详见 [HD residency owner and actual scope](hd-residency.md)；这是实际 Node 导出/inspect 和 WebGPU/GL mock 证据，不是微信真机/GPU 内存/FPS 实测。旧 `editor/src/MiniExport.wang` 不处理 cooked HD staging/未列键忽略，不能使用它来确保容量生效；本次只接 canonical `tools/mini-game.ps1` 的 profile 转发。
- 导出预算仍为 16 MiB 原始本地包总量（`remote/` 目录不计入）；微信主包 4 MB / 总包 30 MB 限制由 `subpackages` 自动拆包处理，见上节。`GameGlobal.BlackEngine.stats()` 新增 `packages`（已加载/全部包）、`remote`（下载成功/失败计数）、`gpu.hdLoaded`（已上传 HD 层数）；`gpu.hdLayers` 为配置的 HD 总层数。
- 仅支持符合引擎受信任 gameplay 源码扫描约束的项目，使用固定本地导入和可选的项目内 Framework233 副本。不支持 3D、GLB、启用的粒子发射器或平台支付；分包支持普通分包与独立分包，资源支持远程 CDN（不支持远程代码）。原始本地包导出总量不得超过 16 MiB，这是本工具的保守预算，不等同于平台压缩后限额。
- 只发布固定目录和文件，拒绝链接、非法路径与意外加载器。导出工程中包含生成代码和场景数据，不要把私钥、口令等写入游戏逻辑和场景。

## 验证

```powershell
node --test minigame/tests/settings.test.mjs minigame/tests/package.test.mjs minigame/tests/runtime.test.mjs
pwsh -NoProfile -File tools/test-mini-game.ps1
# C++ emitter 已退役，先跑独立 Node 测试（当前 84/84 PASS）：
node --test tools/hot-server.test.mjs minigame/tests/settings.test.mjs minigame/tests/package.test.mjs minigame/tests/runtime.test.mjs
# $results 为上一条生成的 build/mini-games/<id>/results.json
node minigame/tests/verify-post.mjs $results
node minigame/package.mjs --inspect <输出目录> wechat
node minigame/tests/verify-package.mjs <输出目录> wechat --webgpu
```

运行带 `--webgpu` 的硬件读回需安装 Edge 和 playwright-core；依赖在独立目录时，将本次 pwsh 进程的 `$env:NODE_PATH` 指向包含 playwright-core 的 node_modules。将占位路径换成实际目录；抖音将最后的平台参数换成 douyin。静态检查用于刚导出的工程，IDE 添加的个人配置也会被视为额外文件。离线运行时探针与平台 IDE、真机验证是三类证据。导入后应实际检查启动、触摸、横竖屏、暂停恢复、音效与控制台错误；不能以导出成功或模拟 API 运行通过代替实机结果。

对于使用 `tools/new-damage-game.ps1 -Arcade` 导出的新工程，还可以用 `node minigame/tests/verify-package.mjs <导出目录> wechat --arcade` 验证玩法；抖音改为 `douyin`。探针从重开开始，通过触摸分别选中三张护符卡，检查升级暂停、恢复和绘制批次差异。默认速度的 CharmArena 在两个模拟宿主中均于第 2057 tick 暂停，选择不同卡牌后批次不同，同一张卡牌跨平台的批次哈希一致。

### 触摸映射

默认策略（未配置 `ui` 时）：
- 单指轻点：映射确认键 `J`（bit 16），用于标题开始、对话推进、确认选择。
- 单指按住拖动：映射方向键（左/右/上/下），用于移动和选项切换。
- 右上角轻点：映射 `G`（bit 128）菜单；选项态（`pose[2] === 1`）按屏幕左/中/右三分之一映射 `J/K/L`。

以上行为均可由 `minigame.settings.json` 的平台 `ui.touch` 策略覆盖：`choice:"off"` 关闭三分区选择，`tap:false`/`drag:false`/`menu:false` 分别关闭对应手势，`zones` 可给手机端补充任意自定义按钮热区（例如把 K/L 映射到右下角区域）。触摸和暂停恢复会清空热区状态。


## 真实微信开发者工具 CLI 验收（macOS 2.02.2612020，基础库 3.18.1）

用账号下已注册的小游戏测试 AppID 导出 disposable demo2d 工程并走官方 CLI：

```text
tools/mini-game.ps1 -Platform wechat -AppId <test-appid> -OutDir <temp>
  {"files":19,"bytes":3150256,"sha256":"794d8728f3d93b79009fc05f89bc8c81c9ed6b0a9683da5b8824b8c47b53c836","subpackages":1}
cli islogin --port 9420                      -> {"login":true}
cli auto --project <export> --trust-project  -> ✔ auto   # 解锁宿主属性确认
cli open --project <export>                  -> ✔ open
cli auto-preview --project <export> --auto-preview-type mobile --info-output <json>
  -> ✔ auto-preview; total=3150075, main=3096981, /pkg1/=53094
```

过程中 IDE 编译实际暴露并修复两个生产缺陷：`game.json` 分包缺 `pkg1/game.js` 入口（`minigame/package.mjs` 现为每个分包生成入口并纳入 `inspect`），以及微信 JSC 不支持可选链/空值合并（共享 `web/webgl2.mjs` 改为 ES2019 写法）。

本机 macOS 模拟器基础库报 `当前环境不支持 WebGPU`。`backend: "auto"` 在多后端策略下回退 WebGL2；`minigame/tests/runtime.test.mjs` 新增对应回归：`wx.getGPU()` 抛 `当前环境不支持 WebGPU` 时自动选择 `webgl2` 并记录 `fallbackReason`。模拟器内的逐帧 GPU 读回仍需 IDE 图形界面启动预览后由自动化端口抓取，不把 `auto-preview` 上传通过记作真机渲染通过。

### 微信小游戏双后端打包验收（2026-12-26）

`tools/test-wechat-backends.ps1` 在 disposable demo2d 工程上分别以 `-GraphicsBackend webgl2` 与 `-GraphicsBackend metal` 导出微信小游戏包并调用官方 CLI `open` + `auto-preview --auto-preview-type mobile`（AppID/token 仅走环境变量 `BE_WECHAT_APPID` / `WECHAT_DEVTOOLS_CLI_TOKEN`）：

```text
{"ok":true,
 "webgl2":{"sha256":"dcccf778...","files":19,"autoPreview":true},
 "iosMetal":{"sha256":"85ee00d0...","files":19,"autoPreview":true},
 "iphoneOnly":true,"metalMslMetallibBytes":7861}
```

`minigame/package.mjs` 已允许微信 `backend:"metal"`；`minigame/runtime/metal.js` 补齐真实 512×512 RGBA atlas 纹理上传、`setFragmentTexture`/`setFragmentSamplerState`，并在缺纹理接口、坏 atlas 或开启后处理时显式报错；MSL 通过 `xcrun -sdk iphonesimulator metal -std=ios-metal1.2` 编译为 7861 B metallib。Metal 直连仅限微信 iOS 高性能+ 的 iPhone 宿主，Android/PC 不使用该后端；微信开发者工具模拟器逐帧像素读回仍需 GUI「编译」（deskdive 未提供时显式报告缺口）。

### 可选微信开发者工具 MCP 模块（2026-12-26）

`tools/wechat-mcp/server.mjs` 为零依赖 MCP stdio 服务，通过官方 CLI 与自动化端口访问微信开发者工具；在 `opencode.json` 的 `mcp.servers.wechatDevtools` 中可开关（`"enabled": true/false`）。工具：`wechat_status`、`wechat_open`、`wechat_preview`、`wechat_auto`、`wechat_console`、`wechat_eval`、`wechat_screenshot`、`wechat_logs`（读取最新 WeappLog 错误）。AppID/token 仅走环境变量 `WECHAT_APPID`、`WECHAT_DEVTOOLS_CLI_TOKEN`，不写入源码。`pwsh -NoProfile -File tools/test-wechat-mcp.ps1` 冒烟通过（`tools=8, status=true`）。模拟器 app service 未启动时 `wechat_console`/`wechat_eval` 显式报 `automation timeout / no app service`，仍需 IDE「编译」或 deskdive。

### 团结引擎三档回退链（2026-12-26）

`minigame/runtime/backend_policy.js` `probeWeChatHostAsync` 与 `runtime.js` 已按团结引擎策略实现真正能力探测与逐档回退：仅当 `createMetalContext/getMetalContext/getNativeMetalDevice` 返回完整桥（`createLibrary/createRenderPipeline/createTexture/createSampler`）才认定 Metal 可用；否则先回退 WebGPU（真实 `requestAdapter()` 成功才认定可用）；WebGPU 也不可用才回退 WebGL2。运行期按 `selection.chain` 顺序逐一尝试，不再从 Metal 失败直接跳 WebGL2；显式 `metal` 仅用于微信 iOS 高性能+ iPhone，Android/Douyin 不接受该后端。新增两项链路回归，`minigame/tests` 109/109，`tools/test-wechat-backends.ps1` 双端包体运行时与 auto-preview 全绿。

### 开发者工具清理与不推送手机（2026-12-26）

- `tools/test-wechat-backends.ps1` 测试前先执行 `cli quit` 关闭所有旧项目窗口，默认**不调用 `auto-preview`**（避免向手机推送/同步小游戏），仅显式 `-AllowPhonePreview` 时才生成预览二维码。
- `minigame/runtime/backend_policy.js`：WeChat DevTools 模拟器 `platform='devtools'` 不调用 `wx.getGPU()`，避免基础库打印 `WAGame.js:1 当前环境不支持 WebGPU`；显式 `metal` 包在模拟器上按团结引擎链回退 WebGPU→WebGL2 并记录 `native Metal bridge requires WeChat iOS`，真 Android 仍显式拒绝 Metal。
- MCP 新增 `wechat_quit`/`wechat_reset`（关闭旧窗口后只打开一个项目），需 MCP 服务重载后出现在工具目录。

## 小游戏平台渲染后端特殊性与多级回退（2026-12-26 定稿）

小游戏与普通原生/浏览器平台不同：**同一个包要在多种宿主能力下运行**（微信 iOS 高性能+、微信开发者工具 macOS 模拟器、Android WebGPU/WebGL2 宿主、抖音、PC），因此后端不是「一个平台一个后端」，而是**按宿主真实能力多级回退**；其它平台按单一显式后端构建，不支持即报错。

### 平台矩阵

| 平台 | 允许后端 | 回退链 | 不支持行为 |
| --- | --- | --- | --- |
| 微信 iOS（iPhone） | `auto`/`metal`/`webgpu`/`webgl2` | `metal → webgpu → webgl2` | 仅 `metal` 显式请求且无完整原生桥时进入链 |
| 微信开发者工具（macOS，`platform='devtools'`） | 同上 | 显式 `metal` 包 → `webgpu → webgl2` | 不调用 `wx.getGPU()`（避免 `WAGame.js:1 当前环境不支持 WebGPU`）；`fallbackReason` 明示 `native Metal bridge requires WeChat iOS` |
| 微信 Android / PC | `auto`/`webgpu`/`webgl2` | `webgpu → webgl2` | 显式 `metal` 报错 `Metal is only available on WeChat iOS` |
| 抖音 | 仅 `webgpu` | `webgpu` | 无 WebGPU 直接报错，禁止回退 WebGL2 |

### 其它平台对照

- Windows 默认 D3D12，可显式指定 `-GraphicsBackend wgl`。
- macOS / iOS 原生：`MTLDevice`（Metal）；iOS Simulator 若无 `supportsRaytracing` 显式报告能力不足。
- Android 原生 Player 使用 Vulkan 1.0 和 BE2/BEM3。
- Web 浏览器使用单线程，默认优先 WebGPU。浏览器与小游戏共享 `web/webgl2.mjs`。

### 关键实现与证据

- `minigame/runtime/backend_policy.js`：`probeWeChatHostAsync(wx, canvas, want)` 真探测 Metal 桥完整 ABI 与 WebGPU `requestAdapter()`；`selectBackend` 输出 `{backend, requested, chain, fallbackReason, directMetal}`。`devtools` 跳过 `wx.getGPU()`。
- `minigame/runtime/runtime.js`：按 `selection.chain` 顺序逐档尝试（不再 Metal 失败直跳 WebGL2），失败原因汇入 `fallbackReason`；`readAtlas` 同时接受 `ArrayBuffer` 与 `ArrayBufferView`。
- `minigame/runtime/metal.js`：仅微信 iOS 高性能+ iPhone 生效，校验完整纹理上传 API，缺接口/坏 atlas/启用后处理均显式报错；MSL 经 `-std=ios-metal1.2` 编译为 7861 B metallib。
- 回归：`minigame/tests` 111/111（含团结链与 devtools fallback）；`tools/test-wechat-backends.ps1` 双端导出 + 包体运行时（`webgl2` 真 GL 像素 `[36,87,88,255]`、`iosMetal` 3 帧/atlas）与 `metal` 包在 devtools 下回退 WebGL2 全绿；测试前 `cli quit` 清旧窗口，默认不跑 `auto-preview`（不向手机同步）。
- 已知宿主限制：微信开发者工具模拟器 app service 未连自动化端口时，需 IDE「编译」或 deskdive；旧缓存包会复现历史报错，必须以新导出包路径编译。


## 固定步长追帧：持续触区与单次输入（2026-12-31）

`minigame/runtime/runtime.js` 每次渲染帧先合并持续拖拽与已按住的触区（`held | zoneHeld`），然后加入单次待处理输入（`pending`）。追帧需要多个逻辑 tick 时，仅当单次输入改变持续位掩码才拆分；后续 tick 一直保留持续触区。短按脉冲仍只用于第一个 tick，释放触区后后续 tick 不再保留该位。不改变固定步时钟、绘制、音频或手势映射。

实际对应本地合成回调测试：初始 Mac ARM64 Node26.15.1 预期失败，50ms 模拟追帧实际调用 `[[1,2],[2,0]]`，而持续按住右键应为 `[[3,2]]`（证据 `d82a011d29ea6bcb2a9d88d09e8c788fc8897be9d91a72f12ac6e04b86a5e088`）。修复后同一源代码快照及测试，在隔离 Linux x64 官方 Node26.15.1（安装包 SHA-256 `382e7f8a496c242fcfa2063d23d7904cb5b0629a6cb059e26548f047511e41ae`）实际 4/4 通过：新增持续右键、短按 K 脉冲、双触区、分别释放与拖拽合并，以及原三个单次输入、拖拽生命周期、触区策略用例；证据 `ffe5e55b5cb26d4b3b8e2a702152998789c6accedadba588172e61d44f06c643`。Mac 与 Linux 使用相同 33 项原始文件及同一 patch，测试 runner 只改 Node 可执行路径。非真机、无平台上线或物理 FPS/延迟收益、未运行完整回归。


## 首次成功绘制之前不接收触摸（2026-12-31）

初始化完成不等于已有可见画面。例如第一批 HD 纹理仍等待必需资源时，`runtime.js` 可创建游戏实例但尚未进行成功绘制。触摸入口现在还要求 `firstDrawn`；首次绘制前不保存触区、拖拽或点击，不触发调试手势或菜单/选择音效。首次成功绘制后，原输入及后续资源流式加载语义不变。

隔离 Linux x64 官方 Node26.15.1 合成回调验证：原代码在必需 HD 包挂起、0 次绘制时错误播放 `back.wav`，实际预期失败证据 `c2b1a0ca67cb55d62e8236cb1b1fcdb71c6fdf2663eac7dff27d83011e959e45`。同一快照仅加 `!firstDrawn` 触摸入口条件，修复后 6/6 实际通过（`f1a37eb054c834590022f8d1fa5b85e7c72ad18b8d8e2fe66849c2a288900df1`）：两个新增测试分别验证首绘前无菜单/选择音频、触区或调试动作，必需包释放后首帧无输入污染且正常点击进入 ABI 位16；以及 HD 单物理层重复 A、切换到 B 复用槽0、同一批 A+B 硬拒绝。原四个指定单次输入、拖拽生命周期、多触区及 lazy HD/音频测试不变。单层是同时需要的不同逻辑图层的硬上限，不是质量降级或压缩方案；超过则停止，显式 WebGPU/WebGL2 模式不回退。合成 mock，无实际设备、显存、FPS、启动时间或完整回归主张。


## Hide 后不重放旧的异步音频请求（2026-12-31）

音频文件可继续通过既有共享下载、分包与缓存路径完成；这不代表旧播放意图仍有效。小游戏 Hide 调用 `sounds.stop()` 时使此前捕获的播放代次失效，close 同样失效并释放已有 voice。远程或分包 promise 的旧回调不能创建/启动 voice 或记录过期播放错误；新鲜可见输入仍能播放同一码流文件，既有同步播放、正常错误统计和资产缓存语义保留。不增加下载取消、真实设备调用或音频转换。

隔离 Linux x64 官方 Node26.15.1 实际合成 mock：初始旧逻辑在 Hide 后完成远程下载，错误播放缓存路径 `userdata/be_remote_assets_tap.wav`，预期无播放（失败证据 `99bee699abde76283f33207867dc876fe55c5004f21b6412ac7c6a9317a181c0`）。仅添加音频播放代次隔离，修复后四个指定用例实际4/4（`f21d9208d7654a403f0caf36e18af59ec04912077771dee9fe7c48fd89b3aa17`）：新用例两个分支，远程缓存完成发生在隐藏态、分包完成发生在 Hide/Show 后，均旧意图无 voice，恢复后新点击仍使用同一已缓存/加载资源；原三个音频错误/释放、远程缓存/重试及 lazy HD/音频用例不变。初始测试使用当时待发布的精确首绘修复源，之后该父提交已正常公开并复核全部33项原文件 SHA/Git blob，相同字节未重跑。无真实音频、音乐、设备、外部网络、FPS 或完整回归主张。
