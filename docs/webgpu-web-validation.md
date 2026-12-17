# BlackEngine HTML / WebGPU 玩家

## 工程后处理

在编辑器选择 **Build Settings → Web (WebGPU) → Export Web**，或运行 `pwsh -NoProfile -File tools/export-web.ps1 -Project $project`。仅适用于可信 Demo2D / Demo3D gameplay 工程。成功后输出 JSON，`output` 指向本次独立的 `build/web-<id>`，`entry` 为 `index.html`。用 HTTPS 或 localhost 提供整个目录，不能直接双击 HTML。启动页面通过 WebAssembly 运行玩法，WebGPU 绘制；这不是微信和抖音的游戏包。

与 [Windows 玩家](windows-post-volume.md)共用 `assets/post.json`。导出时校验 `be.post/1`、编译前后核对摘要。浏览器只在启用时写入 canvas 的 data-post 和本地 post.mjs。小游戏直接使用同一份 [WGSL 模块](../minigame/runtime/post.js)。未配置和禁用都不分配中间表面、不增加 draw。启用时颜色表面占用约 4 字节/像素，尺寸改变才替换。先绘制场景和已有粒子，再用全屏三角形处理画布内画面；不处理 HTML 界面。小游戏按实际画面范围裁剪，黑边不受辉光和调色影响。LDR，不是 HDR。修改后处理配置需重新导出；本地开发预览中，修改或删除配置需新建 profile，不会作为代码候选偷偷替换。

复验需可用的 Edge 硬件 WebGPU 和 playwright-core。以下命令在引擎根目录运行：

```powershell
pwsh -NoProfile -File tools/test-export-web.ps1
pwsh -NoProfile -File web/test-post-volume.ps1
pwsh -NoProfile -File web/test-post-reload.ps1
# 把上一条打印的 post-test-… 传给 $profileId
node web/verify-post-reload.mjs $profileId
```

导出测试核对旧包保持、非法输入和链接拒绝。像素测试针对两个工程分别构建缺省、禁用和启用版本，检查初始帧、粒子合成、窗口变化以及中间表面释放。启用时逐像素比对独立 CPU 参考，禁用时要求与缺省逐字节相同。代码预览另核对本地候选生效、姿态迁移和前后两张纹理。

## 层级启用状态首帧对照

在引擎根目录运行 `pwsh -NoProfile -File tools/test-scene-active.ps1 -WebExport -WebGPU`。除 Web 打包工具外还需要硬件 WebGPU、Edge，以及 Node 可解析的 `playwright-core`（可用 `NODE_PATH` 指向已有 node_modules）。脚本创建独立 gameplay 工程并烘焙两份手工展平的参考场景，不修改现有工程。已有匹配的 Editor 激活 QA 目录时，也可直接运行 `node web/verify-scene-active.mjs <QA目录>`。

- 输入为 QA 目录下的 `players/web/`、`world.bemesh`（关闭）、`on.bemesh`（开启）。本专项要求首个静态立方体为橙色 Tip，随后为青色 Keep。先验证关闭产物与 world 逐字节一致，且相对 on 仅少 Tip 的 12 个三角形。
- Playwright 启动独立无头 Edge，在两个隔离上下文从临时回环 HTTP 服务加载。关闭状态直接读取导出包；开启对照只在浏览器内替换 BE2 响应和 HTML 中对应摘要，不修改磁盘包。缺硬件适配器或仅软件回退时失败。
- 对两个真实玩家首次提交的 1280×720 WebGPU 纹理作 GPU 回读，按世界顶点投影检查 Tip 消失、Keep 保留、投影框外像素不变。记录 draw 顶点数、适配器、场景与 RGBA 摘要。证据放在 QA 目录的 `webgpu-active/`（重跑追加随机后缀）下：`off.png`、`on.png`、`report.json`。图片不含 HTML 覆盖层，测试不是帧率基准，也不证明运行中切换。

## 游戏身份、同源部署与升级

传 `-Project` 的 2D、3D 构建默认写入 `dist/projects/<applicationId>/web`，显式 `-OutDir` 仍优先。旧项目缺 `player.settings.json` 时先运行 `pwsh -NoProfile -File tools/player-identity.ps1 -Project <目录> -Initialize`，不要在每次构建前重置 ID。创建模板时可传 `-ApplicationId`，否则自动生成。复制成另一款游戏时必须分配新 ID。已发布的同一款游戏升级时保留原 ID，修改版本和构建号。旧的无 ID 项目缓存不自动导入，以防误认其他游戏。

- `index.html` 的 title 来自 `game.settings.json`，以 HTML 文本转义；canvas 的 `data-application-id`、`data-app-version`、`data-app-build` 取自重新校验的工程身份。更新源不能指定缓存身份。缺失或非法的工程元数据不能回退到引擎示例。
- 独立更新的 IndexedDB 按应用 ID 分库，再按 URL、公钥、流区分。BE4 按应用 ID、URL、公钥、选择器分库和写锁；包含清单、版本下限、分块、灰度桶。各页使用自己的 Dedicated Worker，无共享 Service Worker、localStorage 或 Cache Storage。相同源站更换目录、标题、版本、构建号不影响同一身份的缓存；更换域名、协议、端口、公钥或更新地址不继承。没有项目的引擎示例保留原规则。
- **项目热更签名 BEP1**：打包后的 canvas 标有 `data-update-protocol="BEP1"`。BE1–5 线上仍传 `BE<种类>:<资源版本>:<sha256>:<签名>`。项目验证的 ASCII 字节是 `BEP1:<applicationId>:BE<种类>:<资源版本>:<sha256>`，不带换行、BOM 或空格；用 ECDSA P-256/SHA-256 与 64 字节 P1363 签名，标准带填充 Base64。项目 ID 仅取本地打包值；不含应用版本、构建号和标题。缓存和网络使用同一验签逻辑，验签失败不尝试旧签名。即使公钥和内容相同也不接受其他项目。非项目示例使用无前缀签名，不接受项目签名。
- **升级时重新发布资源**：项目独立流库改为 `blackengine-player-BEP1:<id>`，包库及写锁名改为 `blackengine-bundle-BEP1-<作用域摘要>`。不读取、删除或迁移旧项目缓存，旧版本下限不参与新协议。使用独立新目录发布，不覆盖受其他域签名保护的现有清单。组合包用 `tools/publish-bundle.ps1 -Project <目录>`；独立资源或显式图发布传相同的 `-ApplicationId <id>`。签名需由受信发布方持有，客户端只装公钥。整个站点包需一起更新，避免旧 HTML、模块、Worker 混用；上线采用版本化目录或强制重新验证静态文件。
- 此处防止误投递和跨应用缓存复用，不防恶意同源脚本或本地文件篡改。仍建议不同游戏分开部署更新地址及签名密钥。离线回归指更新源离线，基础 HTML / WebGPU 包仍由站点提供，不含 PWA 安装或游戏进度持久化。

实测复现（需要下文的 Web 工具链与 Edge、playwright-core；已有同名干净 1.0.0 build 1 工程时跳过创建）：

```powershell
$env:WANG_EXE=(Resolve-Path ../wang/target/release/wang.exe).Path
pwsh -NoProfile -File tools/templates.ps1 -Action Create -Id demo2d -ScenePreset gameplay -Project "$pwd/build/garden" -ApplicationId com.neko233.samples.garden
pwsh -NoProfile -File tools/templates.ps1 -Action Create -Id demo3d -ScenePreset gameplay -Project "$pwd/build/islands" -ApplicationId com.neko233.samples.islands
pwsh -NoProfile -File web/verify-identity.ps1
```

若已备好 Garden 1.0.1 build 2，添加 `-UpgradeProject build/garden-v2`；不传时从副本生成。验证脚本会构建两个默认 Web 交付目录，首版只写入独立测试目录。测试用回环服务替换 `updates.json` 响应，不修改交付物；默认交付物未指向测试服务器。真实接入时在 `tools/player.ps1 web -Project <目录>` 后传 `-Bundle -UpdateUrl <HTTPS根地址> -PublicKey <SPKI-DER公钥>`；独立流省略 `-Bundle`。

2026-12-12 Windows x64、Edge 158.0.4370.61、NVIDIA Blackwell 非回退适配器。验证脚本只编辑私有工程副本；首版特殊标题含中文、表情、引号与闭合标签，在 Edge 仅显示为文本。两款游戏依次挂载在同一源、同一路径、同一测试更新地址和密钥上。Garden 1.0.0 build 1 写入资源 v17，Islands 1.0.0 build 1 独立接受 v4。Garden 1.0.1 build 2 恢复 v17、拒绝回退 v16、切换夜图 v18；Islands 的 v4 资源、签名索引、桶和分块摘要未变。随后在不同路径同时开启两页，更新源断开，分别恢复 v18 和 v4，GPU 提交首批 117 个精灵与 65034 顶点。BE4 完整走玩家；独立流由测试页额外调用同一个更新器和 Worker 验证，未将单层测试数据应用到多层 3D 画面。

BEP1 回归使用 `web/identity-feeds.ps1` 调用真实发布脚本，以同一临时密钥签出各域的测试清单。先预置旧协议 v100 的 BE1 数据与 BE4 版本下限，验证新库能独立接受 v17 且旧库不变。Garden 同页收到 Islands v99 和无范围 v100（与 v17 同摘要），再收到 Islands 与无范围 v18（与后续合法 v18 同版本、同摘要）。四轮 × 五种清单均在下载内容前拒绝，旧缓存及活动版本保持 v17。随后同页接受正确 v18、离线恢复。独立场景不带项目，浏览器仍可使用旧协议且拒绝带项目域的 BE1。

证据：`build/web/bep1-build.log` 与 `build/web/identity-61c3ccc8267040eb8048cfdc92e015ac/` 下的 `identity.json`、`identity.log`、`garden-first.png`、`garden-live-followup.png`、`garden-relocated.png`、`islands-retained.png`。同目录 `garden.log`、`islands.log` 为两套完整交互与热更回归；`node.log` 19 项通过，含五类签名的正反向校验。`sample.log` 是独立目录内非项目场景、Web Audio、分块恢复和 BPK2 的浏览器回归。

## 持续帧预算：普通项目包，真实 WebGPU

使用上节的两份未改工程 `build/garden-v2`、`build/islands`（均为 1920×1080、speed=1、palette=0）。需下文 Emscripten 工具链、本机 Edge、Node 及可解析的 `playwright-core`。从引擎仓根目录运行：

```powershell
$env:WANG_EXE=(Resolve-Path ../wang/target/release/wang.exe).Path
pwsh -NoProfile -File web/frame-budget.ps1
pwsh -NoProfile -File web/frame-budget.ps1 -Frames 7200 -Warmup 240
```

默认每个游戏预热 120 帧、测量 1,800 帧；用 `-Frames` 指定 1,000–1,000,000 帧。脚本调用普通 `tools/player.ps1 web -Project`，输出到全新的 `build/web/frames-<guid>/players/`，不改工程、安装或 dist。每次运行打印证据根目录，含两份 `be.frame/1` 报告 `demo2d.json`、`demo3d.json` 与各自同名 PNG。可用 `-BuildOnly` 先构建，再运行输出中的 Node 命令；不复用已有测量结果的目录。切换编译器时显式设 `WANG_EXE`，报告记录其 SHA-256。测量脚本不会装进游戏。

- Edge headless 不伪造时钟、不强制帧率，检查**实际创建设备**的非回退适配器，逐次检查交换纹理实为 1920×1080、单次 draw、2D 实例数或 3D 的 65,034 个顶点。计时结束后才等待队列并截图，验证截图中央游戏区不是纯色。
- 键盘输入仅送至测试页。以 Wang 输出中 2D 已模拟帧数或 3D 悬浮高度的变化作为前进信号，每 24 次变化更换方向，右、下、左、上循环；2D 每 288 次、3D 每 96 次按 R 重开，3D 首段后按空格拾取。检查位移、动画、重置、活跃状态及拾取计分，未将重复呈现计作模拟步。音频探针只将测试页末端增益设为零。
- `samplesMs` 为连续两次 `GPUQueue.submit` 返回时 `performance.now()` 的差，按提交顺序全量保留；`durationMs` 从预热末次提交到测量末次提交。统计的是**提交节奏**，包括调度波动，不是 GPU 执行时间、实际显示刷新率或固定模拟频率。额外的 `callbackMs` 是 rAF 回调入口至提交返回的墙钟时间，含 Wang、主线程及驱动开销；`changedPoseCallbackMs` 只统计姿态变化的提交。观测包装也有少量开销。没有逐帧栅栏、回读或截图。
- `memoryBytes` 是玩法 Wasm 线性内存容量，测量起点、中点、终点及每 300 帧采样。它不代表活跃分配、JS 堆、进程私有内存或显存，容量稳定也不证明无泄漏。默认目标每秒至少 55 次提交且提交间隔 p95 不超过 20 ms；不达标标记 `BUDGET MISS` 并非零退出。硬件不可用、游戏停滞或证据异常直接失败。

### 本机对照（2026-12-12）

Edge 158.0.4370.61，NVIDIA Blackwell 非回退适配器。基线使用 `../wang/target/release/wang.exe`（SHA-256 前缀 `2749f948`），候选为 `../wang/build/frame-candidate/wang.exe`（`f32030c9`）。两次生成器不同，Web 项目编译参数及提交路径相同。分别用原始构建的独立副本串行测量，240 帧预热 + 7,200 次连续提交，单游戏约 30 秒；本机同时可能有其他构建和测试负载。

| 工程 / 生成器 | 次提交/秒 | 间隔 p95 / p99 / 最大 ms | 间隔超 16.67 ms | 回调 p95 / 有姿态变化的回调 p95 ms |
|---|---:|---:|---:|---:|
| garden · 基线 | 239.42 | 5.2 / 5.6 / 39.1 | 2 | 1.1 / 1.3 |
| garden · 候选 | 239.60 | 4.9 / 5.3 / 36.5 | 1 | 0.9 / 1.0 |
| islands · 基线 | 239.80 | 4.4 / 4.5 / 10.1 | 0 | 0.3 / 0.3 |
| islands · 候选 | 239.60 | 4.4 / 4.6 / 38.0 | 1 | 0.3 / 0.3 |

四次均过预算门槛，但有少量长间隔。每次均观察到 1,802 次姿态变化，不是每秒模拟 240 次。2D 每次 7 次重置、峰值 141 个实例；3D 每次 18 次计分归零。各 25 次线性内存采样均为 16 MiB。候选的 2D 回调 p95 较短；提交节奏主要受浏览器调度影响，不能据此声称普遍提高帧率。玩法 Wasm 文件大小：2D 1,413,581 → 1,379,280 B，3D 812,325 → 804,170 B。此处不是长时间稳定性认证。

长测证据在 `build/web/frames-1e3ac4f60e3f4b78b32eef9c4a4bc063`（基线）、`build/web/frames-36bee64c9d204bb685e195648e894b5f`（候选）。默认长度的两次复核也均达标：`build/web/frames-886baf69e81d440ea80316d6c81d4aeb` 和 `build/web/frames-3be1349f3acd4b62b8156383ab1d84ff`。

**字节等价另测**：自然时钟下键盘事件的到达帧可能不同，不能直接拿两个浏览器结果做逐帧等价判定。用 `node web/verify-frame-parity.mjs <基线目录> <候选目录>` 对上述两个可信本地构建运行相同输入回放，包括 0、1、2 tick，编译默认速度和 2/3/4 倍速，重置与拾取。每个项目各 1,800 组 Wang 返回的 68 个 Float32 姿态逐字节相同；2D 另比对 1,800 个实例批次，共 252,346 个实例记录，3D 核验 6 次拾取及隐藏状态。日志 `parity.log` 位于候选长测目录。此步骤不参与计时。

## 开发专用：同页替换 Wang 玩法代码

这是一条**只面向可信本地工程**的开发流程，区别于下节的签名资源热更。需要 WebGPU、Wang release CLI、Emscripten、Node 和 pwsh 7.5+（工具链安装见下文）。普通 `tools/player.ps1 web` 的项目包没有开发栏、候选加载器和快照 ABI；不向已部署版本发布代码。

```powershell
$env:WANG_EXE=(Resolve-Path ../wang/target/release/wang.exe).Path
pwsh -NoProfile -File web/build-reload.ps1 -Project build/islands -Profile islands-dev -Generation 0
node web/serve-reload.mjs islands-dev
```

在 Edge 打开打印的 `http://127.0.0.1:端口/`，不要关掉这个前台服务器。先移动和拾取，再修改自己工程的玩法函数体。例如在 3D 工程的 `src/demo3d.wang` 改水平移动系数。另一个终端使用同一工具链：

```powershell
pwsh -NoProfile -File web/build-reload.ps1 -Project build/islands -Profile islands-dev -Generation 1
```

在**原页面**点“加载本地模块”，选择刚生成的 `build/web/dev-islands-dev/game-1.bewang`。开发栏显示生效的代号、源摘要前缀和迁移字节数。失败时保留旧会话，修复后用更大的代号重试。2D 工程步骤相同，另取一个 profile。按 Ctrl+C 停止服务。刷新页面回到 G0，不持久化进度、也不自动监视文件。

- Profile 名为 1–48 位小写英数和连字符，首字符必须为英数。首次构建要求新目录，后续生成独立文件不覆盖旧候选，不能跨 profile、项目、2D/3D 模式或快照布局使用。修改类布局、导入、内置速度、Emscripten 绑定时需新建 G0。开发构建使用 `-O1` 保持 WebAssembly 接口名稳定，检查的是**整个**初始 JS 绑定的 SHA-256。资源改动请重新建 G0，或单独使用数据热更工作流。
- 仅从文件选择器读取候选，Web 服务器只提供固定的本机初始页面和资源，不提供源码、候选、写接口或远程代码更新。文件由 32 字节 SHA-256、ASCII `BEW1` 头和不超过 32 MiB 的浏览器 Wasm 组成；摘要覆盖头和模块，仅校验完整性，**不是发布签名**。不要加载他人发送的候选。可信工程代码若死循环、耗尽内存或访问外部状态，不保证可恢复。
- 异步准备候选模块后，主线程一次性获取最多 4 MiB 的 BES1 快照；仅传字节，不传跨实例指针。候选先在独立恢复的会话执行零 tick 姿态检查，2D 还检查实例批次；再从原快照恢复正式会话。成功后切换全部 ABI 调用并在旧模块销毁旧句柄。失败不销毁活动会话，不更换页面或 WebGPU 管线。模块全局量会重建，不作为可迁移会话状态。

自动化：备好本章用到的默认 `build/garden-v2`、`build/islands` 及 playwright-core，运行 `pwsh -NoProfile -File web/reload-fixtures.ps1`，随后执行它打印的 `node web/verify-reload.mjs ws-…`。编译只改隔离副本，固定初始 speed=2。浏览器测试控制帧间隔，用键盘移动，3D 先拾取；从 WebGPU 提交源读取姿态，断言每次切换前后零时间状态相等、原 GPU 管线继续使用、选文件期间无网络请求。此处浏览器使用 WebAssembly；不是 iOS、Android 或 Windows 原生应用的交付方式。

实测（2026-12-12，Windows x64，Edge 158.0.4370.61，NVIDIA Blackwell 硬件适配器，非回退）：

| 工程 | 每 tick 水平位移：基线 → G1 → G5 | BES1 | G1 / G5 编译时间 | G1 / G5 同步迁移耗时 |
|---|---|---:|---:|---:|
| 2D garden-v2 | 1.5333 → 3.0667 → 0.7667，帧计数每次递增 2 | 9,729 B | 25.27 / 29.49 s | 26.3 / 21.6 ms |
| 3D islands | 0.16 → 0.32 → 0.08，保持 1/3 得分与已拾取目标隐藏 | 1,104 B | 13.63 / 12.06 s | 11.4 / 8.1 ms |

两项目的 G2（字段变化）、G3（语法错误）均未生成候选。旧代号、跨工程、SHA 损坏、外层摘要正确但 Wasm 无效、G4 零步试帧失败（3D 姿态 / 2D 批次）、注入 BES1 损坏均不替换 G1，正常 G5 再次加载成功。同步迁移为主线程从取快照到释放旧会话的单次计时，不含读文件和实例化，2D 此次超过 60 Hz 单帧预算，不能保证无停顿。

证据：`build/web/reload-final.log`、`build/web/ws-c7c8003c7b/` 下的 `edge.log`、`*.json`、`*-before.png`、`*-after.png`、`guards.log`、`node.log`（20/20）。另用正常入口将两项目输出到 `build/web/ws-138a22f677/release-*`，`release-check.log`、`regression-*.log`、`tuning.log` 分别记录开发加载器隔离、硬件交互回归和 BPK3 设置回归。

## 项目速度、配色和粒子热更（BPK3 / BPK4）

以下 BPK3 说明适用于无粒子文件的工程。显式配置（含停用）发布 [BPK4](live-particle-settings.md)，只改参数时复用已验证的资源。Worker 准备后提交 IndexedDB，主线程确认渲染器仍可用才切换整组并回复成功；设备在提交间隙丢失时拒绝整组激活，刷新页面后从缓存重新验签。`pwsh -NoProfile -File web/test-live-particles.ps1` 覆盖整组替换、复用、事务中止和两条设备丢失路径。

项目构建传 `-Project <目录> -Bundle -UpdateUrl <根URL> -PublicKey <公钥.der>`。用同一 ID 的 `tools/publish-bundle.ps1 -Project <目录>` 发布，`game.settings.json` 的 `palette=1` 选 `night`，0 选图的默认组。未显式传 `-AssetGroup` 时内置配色不锁定远程组。显式选择器只固定资源组，不固定速度。用 `-Graph` 手工发布 BPK3 时须同时给 `-ApplicationId`、`-GameSpeed 1..4`。只更新资源、不发布未知代码。

Worker 只接受 BEP1 项目域内签名的 BE4 索引，验证目录摘要后解析首行 `BPK3:<灰度>:<默认组>:<速度>`。速度必须是单个 ASCII 数字 1–4；目录其余规则及上限同 BPK2。无项目、签名域错误、速度非法均在请求分块前拒绝。校验完整资源、准备 GPU/音频、提交 IndexedDB 后，主线程在下一次模拟前同步切换资源并向 **原 Wang 会话** 调用一次 `BEGameSpeed`。选择的资产与当前完全相同时仍验证所有字节，复用现有 GPU 和音频资源。较新有效的 BPK1、BPK2 调用速度 0，恢复编译时默认值；独立流不更改速度。

启动时等本地验签和恢复决定，不等远程网络；损坏的缓存不作为速度来源。还原的是签名设置与资源，不存档玩家进度。现场修改设置需要发布更高资产版本；普通游戏发布包默认未绑定任何试验更新源。

复现用上节升级版 `build/garden-v2` 和 `build/islands`，两个模板均为默认 speed=1、palette=0，需官方工程 ID、Edge、playwright-core 及下文工具链：

```powershell
$env:WANG_EXE=(Resolve-Path ../wang/target/release/wang.exe).Path
pwsh -NoProfile -File tools/player.ps1 web -Project build/garden-v2
pwsh -NoProfile -File tools/player.ps1 web -Project build/islands
$proof=New-Item -ItemType Directory ("build/web/tuning-"+[guid]::NewGuid().ToString("N"))
pwsh -NoProfile -File web/tuning-feeds.ps1 -OutDir $proof.FullName
node web/verify-tuning.mjs $proof.FullName
node --test web/*.test.mjs
```

本机 Edge 158.0.4370.61、NVIDIA Blackwell 非回退适配器实测。测试用隔离工程副本和仅驻内存的签名私钥；本机回环服务器只替换测试请求中的 `updates.json`，不改发布包。控制 rAF 提供的时间戳并手动触发原 30 秒轮询回调，真实键盘输入、Wang 模块、Worker、IndexedDB 和 WebGPU 绘制不替换；在提交 uniform 的源数组读取 Wang 帧输出。探针音频输出为零增益。

| 同进程步骤 | 2D garden 每 tick 模拟帧数 | 3D islands 每 tick 左移距离 |
|---|---:|---:|
| v1，随后同钥跨 ID、已签速度 9 的 v99 被拒 | 1 | 0.08 |
| v2 只改速度，0 新块，0 新纹理/模型上传；夜版缺块仍保留 v2 | 3 | 0.24 |
| v3 夜版补齐；拒绝 v1 回放；更新源断连重开首帧即 v3 | 4 | 0.32 |
| v4 BPK2 → v5 BPK3 → v6 BPK1 | 1 → 2 → 1 | 0.08 → 0.16 → 0.08 |
| 显式 main 接受 v3 速度但仍为日版，0 新块 | 4 | 0.32 |

夜版自动选择组时，2D 更换图集仅下载 1 块，3D 下载 13 块，实际绘制从 65,034 变为 74,250 个顶点；热更前后角色状态一致，已拾取的目标仍隐藏且计分保持 1/3。重开后得分归零。另通过 Node 20/20、BEP1 身份隔离、两个项目常规交互及非项目硬件回归。证据在 `build/web/bpk3-build.log` 和 `build/web/identity-81b2804c998e4a8f946f079ee558eb87/` 的 `tune.log`、`tuning/*.json`、`tuning/*-day.png`、`tuning/*-night.png`、`identity.log`、`garden.log`、`islands.log`、`sample.log`。

## 2D 精灵工程（WebGPU 实例化）

需要同下文的 Wang、Emscripten、Node、Edge 与 playwright-core。对可信工程执行，已有工程跳过 Create。

```powershell
$env:WANG_EXE=(Resolve-Path ../wang/target/release/wang.exe).Path
pwsh -NoProfile -File tools/templates.ps1 -Action Create -Id demo2d -ScenePreset gameplay -Project "$pwd/build/game2d"
pwsh -NoProfile -File tools/player.ps1 web -Project build/game2d
$id2 = (& ./tools/player-identity.ps1 -Project build/game2d).applicationId
node web/verify-player.mjs "dist/projects/$id2/web"
node web/verify-browser.mjs "dist/projects/$id2/web" build/web/sprites build/game2d
```

在 HTTPS 或 localhost 下打开输出目录的 `index.html`。WASD、方向键或在画布中拖动移动；自动攻击；升级时按 1/2/3 或点选三栏；R 或点右上角重置。每个有效模拟步读取锁存输入，窗口失焦清空。与 3D 相同，仅在 Web 端编译和加载项目 WebAssembly，不从热更源执行代码。

引擎自动传 `-Game -Sprites`。BEGameFrame 按 60 Hz、每帧最多补 8 步更新 Wang 会话；BEGameSprites 按实际目标宽高生成游戏和 HUD 的同一有序批次。每批 1–1024 个 32 字节实例，共享一个动态 VBO，单次 draw(6, count)，无深度、无剔除，直通 alpha 混合。着色器在像素空间绕中心旋转，负宽度仅翻转 u；按 16×16 格、每格 32 px 读取 mip 0 整数像素。不上传软件帧缓冲，不绘制 3D 节点或额外 DOM HUD。BE2 保留为图工具数据并照常校验。嵌入和更新均限单层 512×512 BTX1；包内错误使启动失败，更新在 GPU 准备和缓存提交前拒绝不合格图集，已激活版本继续运行。

**实测（2026-12-12）**：Windows x64 Edge 158.0.4370.61，NVIDIA Blackwell 硬件 WebGPU。日志 `build/web/sprites-build.log`、`build/web/sprites-test.log`，证据 `build/web/sprites/{sprites.json,webgpu.png,upgrade.png,night.png,picked.png}`。1280×720 下 3000.1 ms 内 721 次队列提交（非 GPU 完成率）。Node ABI 横竖屏首批 117 / 124 个实例，右移 24 步 x=64→82.4，零宽批次失败无写入。浏览器键盘移动、触控仿真拖动及重置后按 W，第 591 帧升级，116 分 6 击杀。签名 BPK2 从 v1 日版切至 v2 夜版，19 项状态与 197 个实例的批次哈希不变，GPU 读回 SHA-256 从 `54e2b01e…` 变为 `d8bb6854…`。1024×256 和双层 512×512 错包均验证了首启拒绝、热更拒绝与旧画面保留。点击中栏继续、R 重置、更新源断开后刷新从 IndexedDB 验签恢复 v2 通过。独立 3D 构建和 Edge 回归见 `build/web/3d-regression/{build.log,test.log,proof/}`。

## 可操作的 3D Wang 工程（Web 专用）

只对可信工程执行构建：会编译代码并用 Node 实际创建项目会话。需要支持 Wang2cpp 嵌套字段赋值的 Wang CLI、Node、PowerShell 7.5+ 和 Emscripten em++。可设 `BE_EMXX` 为已激活的编译器绝对路径；否则优先用下文的本地工具链，再找 PATH。构建本身不联网安装。Windows x64 如未安装，可**自行选择**运行下列安装脚本一次：从 Emscripten 官方存储下载固定 4.0.23 包与 Python 3.13.3（约 672 MB），验 SHA-256，解到本仓 `build/web/emsdk-4.0.23`，不写系统 PATH。

```powershell
# 可选，仅在需要本地工具链时执行
pwsh -NoProfile -File web/setup-emsdk.ps1
# 目标目录必须不存在；已有工程跳过这行
pwsh -NoProfile -File tools/templates.ps1 -Action Create -Id demo3d -ScenePreset gameplay -Project "$pwd/build/game3d"
$env:WANG_EXE=(Resolve-Path ../wang/target/release/wang.exe).Path
pwsh -NoProfile -File tools/player.ps1 web -Project build/game3d
$id3 = (& ./tools/player-identity.ps1 -Project build/game3d).applicationId
node web/verify-player.mjs "dist/projects/$id3/web"
node web/verify-browser.mjs "dist/projects/$id3/web" build/web/game build/game3d
```

浏览器要求 HTTPS 或 localhost、硬件 WebGPU 和 WebAssembly；服务端应为 `.wasm` 设置 `application/wasm`。项目 Wang 源码经 `build-cpp --emit-cpp`、共享 `emit-game.ps1` 和 em++ 生成独立的 `gameplay.wasm` 与 ES 模块；只在浏览器执行这个 Web 产物，不在原生平台套 WebView。没有在 JavaScript 重写移动、拾取、计分或目标位置。页面验证 WASM 的包内 SHA-256（用于检出缺件、混版，不代替信任 HTTPS 站点），一次创建 Wang 会话并从 ABI 读取 17 个 vec4。仅接受随包代码，不从更新源下载脚本或 WASM。换项目代码要重新构建发布。

- WASD 或方向键移动，Q/E 环绕，空格拾取，R 重置。触屏用方向面板和拾取、重置键。输入按 60 Hz 固定步采样，短按锁存到下一步，一帧最多补 8 步；失焦清空按键，后台停步。屏幕尺寸取项目设置或构建参数，画布匹配实际 CSS × DPR；竖屏游戏额外等比缩放投影以容纳场地。
- BE2 槽码为 `actor * 1024 + surface`；0 号沿用基础图元编码，1–16 号仅接受 256–515，三角形三个原始码必须完全一致。无玩法的场景展示使用零变换。WebGPU 每帧只写相机和位姿 uniform，不重传场景顶点。BE4 签名场景替换不会重建游戏对象；页面刷新可离线恢复资源，**不持久化游戏进度**。更新方式同下文。
- 浏览器测试针对默认 gameplay 样例，第四参数为对应工程路径。会建立独立项目副本改 Wang 目标位置并重编夜版，以区分项目逻辑变更与同页资源更新。生成物和证据均在测试输出目录；触屏验证是 Edge 的触屏仿真，不等于实机浏览器测试。

### 工程实测（2026-12-12）

Windows x64，Edge 158.0.4370.61，WebGPU NVIDIA Blackwell，`isFallbackAdapter=false`。测试过程见 `build/web/game-build.log`、`build/web/game-test.log` 和 `build/web/game/game.json`。1280×720 下 2999.8 ms 记录 721 次队列提交；这是浏览器提交速率，不是显示器刷新率或 GPU 完成速率。

| 检查 | 结果 |
|---|---|
| 工程编译与作者修改 | 27 个 Wang 模块生成的项目 WASM 为 808920 字节，摘要前八位 384ff49e。ABI 右移 3×8 步 → x≈1.92，拾取得 1 分、槽 2 的 yaw=100，重置恢复。仅在副本把第一个目标 x 从 2.2 改为 −1.4，重编得到 fc160dee；相同操作得 0 分。损坏 WASM 在浏览器启动时拒绝。 |
| 真实按键和像素 | 方向键移至 x≈1.84，空格拾取。直接回读 GPU 颜色附件：首个目标区域金色像素从 4453 减至 277；HUD 从 0/3 变为 1/3，未重复上传顶点。Q 环绕和 R 重置均有位姿验证。见 `webgpu.png`、`game-pickup.png`。 |
| 运行中换资源 | 本地临时签名 BE4 v1 → v2；主版 21678 三角形 → 夜版 24750 三角形，核对真实绘制绑定的 VBO 摘要。分数 1、x≈1.84、隐藏目标和原目标位置不变；来自副本的夜间资源未替换运行中的代码。签名有效但 actor=17、非法余数和混合三角形的 v3 均被拒绝；断开更新源并重新加载后恢复 v2。见 `game-night.png`。 |
| 触控和尺寸 | Edge 触屏仿真点右移和重置，核验 GPU 位姿；DPR 2、428×926 CSS 像素下横版缓冲 856×482、竖版 852×1852。见 `game-touch.png` 和作者改动版 `portrait.png`。 |

## 非工程展示包打包与复验（2026-12-12）

```powershell
pwsh -NoProfile -File ./tools/player.ps1 web -Graph ./assets/models.graph.json
node ./web/verify-player.mjs ./dist/web
node ./web/verify-browser.mjs ./dist/web ./build/web/models
pwsh -NoProfile -File ./web/verify-base-scene.ps1

# 不含模型的 Wang 几何入口和行为回归
pwsh -NoProfile -File ./tools/player.ps1 web -Graph ./assets/behavior.graph.json -OutDir ./build/web/behavior-baseline
node ./web/verify-browser.mjs ./build/web/behavior-baseline ./build/web/behavior
node --test ./web/behavior.test.mjs ./web/catalog.test.mjs ./web/layers.test.mjs

# 不带行为表的多层材质回归
pwsh -NoProfile -File ./tools/player.ps1 web -Graph ./assets/layers.graph.json -OutDir ./build/web/layers-baseline
node ./web/verify-browser.mjs ./build/web/layers-baseline ./build/web/layers

# 经典单层、独立通道及图选择器的完整回归，输出与交付包隔离
pwsh -NoProfile -File ./tools/player.ps1 web -Texture ./assets/player.texture.json -Audio ./assets/player.audio.json -OutDir ./build/web/classic
node ./web/verify-browser.mjs ./build/web/classic ./build/web
```

构建需要 PowerShell 7.5+、Wang CLI（相邻仓库或 `WANG_EXE`）与 Node。打包会运行第二条命令同样的检查，读取烘焙二进制或执行 Web 专用 Wang 模块，验证三角形流，再复制到专用输出目录。浏览器命令针对上述四套参考场景，需要 Node 可加载 `playwright-core`（本机 1.58.2，可用 `NODE_PATH` 指向已有的 node_modules），安装了 Edge 且有可用的非 fallback WebGPU 适配器；缺少条件会报错而不是跳过。测试启动仅监听 127.0.0.1 的临时 HTTP 服务，结束自动关闭。部署时整目录原子发布到 HTTPS（本地开发可用 localhost），为 `.mjs` 提供 JavaScript MIME；不要用 file:// 打开。建议版本化发布目录，避免 CDN 混用多次构建的文件。

`-Texture` 可接收 PNG、调色板 JSON 或分层描述 JSON。构建器把处理后的 BTX1 或 BTX2 文件作为 `base.betex` 一起分发；未传时生成 1×1 白图（重新打包不会残留旧纹理）。首次启动不需要编辑器或更新服务。验证过的 BE3 贴图替换整个基础纹理，不是再叠一层。通用打包允许无动画或单一颜色，实测单金字塔场景 6 个三角形、0 个动画三角形、1 种颜色；32 个三角形等参考断言只在浏览器回归中启用。

可选独立签名更新（BE1–BE3、BE5）：

```powershell
pwsh -NoProfile -File ./tools/player.ps1 web -Texture ./assets/player.texture.json -Audio ./assets/player.audio.json -OutDir ./dist/web-live -UpdateUrl https://assets.example.org/my-game/ -PublicKey ./build/player-public.der
```

- `-UpdateUrl` 与 `-PublicKey` 必须成对传递，否则硬失败；均省略即禁用。提供 P-256 SPKI DER **公钥**，不要把私钥放在站点。跨源更新服务需允许站点读取响应（CORS）。浏览器不跟随重定向、不附带凭证。生产用 HTTPS，HTTP 只允许回环测试。
- 页面可见时启动检查，每 30 秒轮询，忙时不重入。BE1（`manifest.txt`，3 字节 RGB）、BE2（`scene.txt`，`.bemesh` 场景）、BE3（`texture.txt`，`.betex` 贴图）、BE5（`audio.txt`，`.beaudio` 音效库）独立版本、独立缓存，清单返回 204 或 404 视为无更新。先读 IndexedDB 并重新验签、验 SHA-256；新版本哈希不变可复用已验数据。使用 ECDSA P-256 SHA-256 / IEEE P1363，单次请求限时 8 秒，清单上限 168 字节。签名、版本、长度、摘要全部通过后，同一事务写入清单与字节；并发提交冲突下轮重试。已签缓存若仅字节损坏，会保留签名版本下限并允许同哈希修复。
- 场景由模块 Worker 下载并按 little-endian float32 校验（21 个原始参数、可选 99 项行为表、每三角形 33 项，至少 1 个三角形，总长最多 8650836 字节），除保留的行为表魔数外，拒绝非有限值、绝对值超 16777215、无效 RGB24、非法材质码和同一三角形内不一致的绑定。新 VBO 准备成功再提交缓存，失败则销毁候选缓冲；通过后整帧替换投影、光照和几何，保留画布宽高比，行为迁移和颜色优先级见下。无需刷新，暂停时也会重绘。部署 CSP 需允许本站模块 Worker。
- 单层贴图使用 `BTX1`、两个 little-endian uint32 宽高、逐行 RGBA8，尺寸各为 1–2048，总长最多 16,777,228 字节。Worker 验证后准备 GPU 纹理与绑定组，提交缓存后换入并释放旧纹理。仅内容变更时上传；同哈希新版本不重复上传。默认 1×1 白色。对所有绑定贴图的节点使用局部平面坐标（动画前 position − pivot，法线绝对值主轴依次 X→zy、Y→xz、Z→xy），每世界单位重复一次，linear + repeat、无 mipmap，V=0 对应首行。RGB 乘以光照后颜色，alpha 控制混合强度。
- 更新源不可达时保留可信资源，无缓存则用内置值。这里的离线指**更新源**离线；不承诺整个网站离线启动。缓存清空、站点源或公钥变化后不能依靠本地记录阻止旧版本重放。未实现脚本热更、密钥轮换和任意类型素材热替换。

## 静态模型（预烘焙 BE2）

交付版使用 `assets/models.graph.json` 的 main 组，无更新源。构建器读取选中的本地 GLB 网格，烘焙为 `base.bemesh`；浏览器不用解析 glTF。主包使用 `models/orbit.glb` 烘焙的顶点和地面，night 包改用 `models/lunar.glb` 烘焙的顶点。两组共用 8×8×2 贴图、两条音效及 key 27 行为，初态分别为 10、30。

底层 `tools/pack-web.ps1 -BaseScene <绝对路径>` 显式选择模型路径。打包时检查普通文件、BE2 字节边界、行为表、材质层与更新模式，把原始二进制逐字节复制到包中，并将 SHA-256 写入 HTML 的 `data-base-scene`。浏览器按标记只读一次 `base.bemesh`，流式限制 8650836 字节，校验摘要及完整布局后上传 GPU，未通过时停止，不改读原始几何或热更新源。摘要用于检测混包和破损，不能替代可信 HTML 与 HTTPS。后续热更仍要求签名并复验；包内摘要不限制已签新版本。

不传 `-BaseScene` 则保留原有 Wang 几何入口。两条路径共用初始 uniform、材质配对、输入和渲染逻辑。同一专用输出目录由模型版换为图元版时移除旧 BE2；反向替换时移除 `wang_wasm.wasm`、`bundle.json` 和 `wang.pack.json`，不会把无关备用入口发给用户。请勿在正在对外服务的目录直接重复打包。

## 有限状态行为（BE2）

`assets/behavior.graph.json` 的主场景从状态 10 开始旋转。点按画布或按空格切到绿色悬停（20）；右键或按数字 2 切到金色反转（30），120 个 tick 后回到 10。夜间包把悬停改为紫色，抬升从 350 毫米改为 700 毫米，初始状态为 30。此行为基线的两包几何、材质数组和音效相同，和上面的模型示例不同。

若 BE2 的第 21 项（从零计）为 `-16777216`，则顶点从第 120 项开始，最多 65533 个真实三角形；否则仍从第 21 项开始，最多 65536 个。表头为魔数、key、初始 ID，之后 12 行，每行 `id,primary,secondary,after,next,speed,rgb,lift`。宿主和 Worker 都检查整数范围、状态 ID 递增、尾行全零填充、目标存在、超时和下一状态配对。行为表不进入顶点缓冲，也不能执行任意脚本。

Web 以与 Wang `player_step` 对照的整数算法推进：前台每帧耗时先截到 0–4000 ms，再乘 60 并累加上次余数，每满 1000 执行一步，每帧最多 240 步。隐藏期间不补时；减弱动态效果时冻结自动推进，输入仍立即重绘。状态的 RGB 覆盖可着色表面的 BE1 颜色，-1 表示继承；仅旋转顶点在旋转后沿世界 Y 抬升，纹理坐标不变。

提交新场景时，若 key 相同且当前 ID 仍存在，保留状态、已过 tick 和相位；新超时更短且已过期则下一 tick 跳转。否则从新表初态、零相位开始。只有 GPU 准备和缓存提交均成功才切换，独立颜色、纹理、音效更新不重置状态。更新源离线时重验已缓存场景，**冷启动不恢复上次操作的游标**。

## 材质数组（BTX2）

`assets/layers.graph.json` 的主场景绑定 `warm.layers.json`；`night` 指向 `cool.layers.json`，仅第二层从石纹改为玉纹。数组输入为 `be.layers/1`，2–64 个连续编号、等尺寸的 PNG 或调色板。BTX2 头共 12 字节：魔数后按小端编码 uint16 宽、uint16 高、uint32 层数。宽高各 1–2048，总像素不超过 4194304，层序为 1 到 N，像素是紧密排列的非预乘 RGBA8。单层 BTX1 和白色缺省图也使用 `2d-array` 视图。WebGPU 一次写入完整纹理数组，每帧所有三角形一次绘制，不按节点切换绑定组。

场景每顶点仍为 11 个 float32，最后一项 0 表示普通表面，1 表示使用第 1 层、旋转且接受 BE1 着色。扩展值为 `256 + 4 × layer + spin + 2 × tint`，layer 取 0–64，两个布尔值各自取 0/1。层号为 0 不采样，其余层按 layer−1 访问，平面坐标和采样器策略不变。三角形三个顶点的原始码必须相同。

打包和启动时都校验内置场景引用层号不超过数组深度。超过一层的场景只能禁用更新或显式使用 `-Bundle`。Worker 在 BPK1/BPK2/BPK3/BPK4 联网更新和离线恢复新资源时都会先解码贴图，再用其实际层数校验场景；不相容的候选不会准备 GPU 资源、写入生效索引或更新画面。独立 BE2 拒绝层号大于 1 的场景，即便独立 BE3 已上传多层数组。

## Web Audio 手势触发与音效更新（BE5）

`-Audio` 接受音效定义或 PCM WAV，构建器输出 `base.beaudio`。未传则生成只有一帧静音的基线。仅在用户操作时创建 AudioContext：点按或空格触发 ID 1，右键或数字 2 触发 ID 2。有行为表时同时发送 primary 或 secondary 事件，无表时仅前者暂停或继续动画。缺失 ID 不播放；页面隐藏或 pagehide 时停止现有声部并挂起，返回页面后不自动播放。设备打开失败会记录警告，不阻断图形。

独立更新通过 `tools/publish-player.ps1 -Audio` 发布。Worker 校验 BAK1 格式：48 kHz 双声道、有符号小端 PCM16，1–64 个剪辑，ID 从 1 开始严格递增，每条最多 480000 帧，总长最多 6291456 字节。新音效预建为独立 AudioBuffer，尚未播放完的声部继续引用原来的缓冲；最多保留 8 个活跃声部，超出时停止最早的一个。

## 同代发布与回滚（BE4）

```powershell
pwsh -NoProfile -File ./tools/player.ps1 web -Bundle -Texture ./assets/player.texture.json -Audio ./assets/player.audio.json -OutDir ./dist/web-bundle -UpdateUrl https://assets.example.org/my-game/ -PublicKey ./build/player-public.der
```

使用 `tools/publish-bundle.ps1` 生成版本。开启 `-Bundle` 必须指定源和公钥，浏览器只拉取 `bundle.txt`、按 SHA-256 命名的 `.becat` 和 `.bechunk`，不再轮询四个独立清单。目录依次提供 RGB、三角形流、贴图，以及可选的 BE5 音效库；未带音效的四行目录将恢复包内基线，不继承上一版本的音效。这是 BPK1 固定目录；命名分组和共享依赖使用下面的 BPK2。新版本灰度值为 0–10000，浏览器持久化均匀随机桶；桶号小于灰度值才下载新包。不能降级或替换同版本内容；回滚请用更高签名版本重新发布旧资源。

Worker 在独立 IndexedDB 中按站点、项目 ID（非项目按 Worker 路径）、更新根地址、公钥与非空选择器隔离，使用 Web Locks 限制同一作用域中的并发写入。每个 256 KiB 分块（最后一块除外）独立校验长度、摘要并立即落库，下次复用时重验，不依赖 HTTP Range。保留生效包和候选包的全部引用，按唯一哈希计数，两代无重复块时最多 63,439,046 字节，不超过 64 MiB 的分块预算；该预算不含独立离线副本、数据库开销和 GPU 资源。超浏览器配额时保留上个生效包。

先准备音频缓冲、VBO 和贴图，成功后以同一事务写入可重验的完整离线包并清理废块，再同步切换音效库、场景、纹理与颜色。启动时重验签名、目录和每块数据；更新源离线仍可使用已接受版本。同版本同摘要允许修复损坏的本地包。BE4 测试在独立临时 Edge 上下文和本机回环源进行，不读写用户站点的缓存；非公网 HTTPS、非弱网长稳测试。

## BPK2 命名资源组

```powershell
# 不带更新源，直接把 night 烘入内置场景、纹理和音效
pwsh -NoProfile -File ./tools/player.ps1 web -Graph ./assets/player.graph.json -AssetGroup night -OutDir ./build/web/offline-night
# 内置 quiet，联网后仍只选择签名图中的 quiet
pwsh -NoProfile -File ./tools/player.ps1 web -Graph ./assets/player.graph.json -AssetGroup quiet -Bundle -OutDir ./build/web/live-quiet -UpdateUrl https://assets.example.org/my-game/ -PublicKey ./build/player-public.der
node --test ./web/catalog.test.mjs
```

`-Graph` 和单独的 `-Scene`、`-Texture`、`-Audio` 互斥。若只为远程选组，可不传 `-Graph`，此时 `-AssetGroup` 须配合 `-Bundle`，未带 BE5 的远程组会恢复**包内基线**而非延用前一代音效；只有基线也为静音时才是全静音。省略选择器时跟随签名默认包，可由更高版本切换，保持原有 BPK1 缓存和版本下限。指定选择器后拒绝 BPK1、缺失或不完整的包，不退回默认包。不同选择器有独立缓存和灰度桶，切换选择器不等同于删除旧库；选择和灰度不是权限控制。

Worker 先认证 BE4 索引及目录摘要，BPK1 上限 8192 字节，BPK2 上限 262144 字节。BPK2 只接收 ASCII、LF 分隔且无末尾换行，最多 512 行节点；按定义顺序为每个包合并至多 32 个更早的不同引用，验证所有节点和同一哈希的分块长度，即使节点未被选中。菱形依赖必须引用同一资源 ID；同种类的两个不同 ID 即使内容相同也冲突。仅下载和持久化选中包的 BE1、BE2、BE3 与可选 BE5 数据，完整签名目录另存以供离线复验。缓存离线副本丢失时，独立保存的签名索引仍阻止降级。只支持一次激活一组场景资源，不是任意类型或多场景流式加载。

经典浏览器回归包含临时密钥生成的边界图。以下另测发布工具和真实公钥配置；用全新目录，本机回环服务只读公开的目录与分块。私钥只在进程内使用：

```powershell
$dir = [IO.Directory]::CreateDirectory("build/web/interop-$([guid]::NewGuid())").FullName
$key = [Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
try {
    [IO.File]::WriteAllBytes("$dir/public.der", $key.ExportSubjectPublicKeyInfo())
    & ./tools/publish-bundle.ps1 -Graph ./assets/player.graph.json -Version 2 -Signer $key -OutDir "$dir/feed"
} finally { $key.Dispose() }
node ./web/verify-published-graph.mjs $dir
```

将上例的 `assets/player.graph.json` 换成 `assets/layers.graph.json`，同一验收脚本会检查主包与夜间包实际选中的数组，并将证据写入 `build/web/layers/`。换成 `assets/behavior.graph.json` 则验证两个状态表场景，证据目录为 `build/web/behavior/`。签发 `assets/models.graph.json` 时使用 `node ./web/verify-published-graph.mjs $dir --models`，输出在 `build/web/models/`。

## 实测及边界

仅图元路径的 `web/player.wang` 在浏览器启动时通过 Web 专用 WASM 执行共享的 `src/player_geometry.wang`，从 `src/player_scene.wang` 输出相机矩阵、光照与带法线、颜色、旋转中心的真实几何数据。宿主创建 WebGPU 设备和深度缓冲，由 `player.wgsl` 做旋转、投影、Lambert 着色；每帧只更新 uniform 并提交一次绘制，不逐像素调用解释器。无行为表时点击画布或按空格暂停/恢复，减弱动态效果偏好下初始暂停。无 WebGPU 明确报错，不用软件截图冒充。该通路不是通用的 Wang `graphics/webgpu.wang` 设备绑定；后者仍未链接。

行为基线通过统一入口构建 14 模块，32 个三角形（12 个旋转），4 种颜色，8×8×2 内置数组、两条音效和 3 个行为状态。无头 Edge 158.0.4370.61，NVIDIA Blackwell，非 fallback；1280×720 首尾 2995.9 ms 记录 719 次 GPUQueue.submit，即 239.7 次提交/秒，**不是物理屏幕 FPS 或 GPU 完成时间**。浏览器回归在本机通过：

| 验证 | 证据或预期结果 |
|---|---|
| 模型渲染与运行中换包 | Edge 158.0.4370.61，NVIDIA Blackwell，非 fallback，1280×720，2995.9 ms 内记录 720 次提交。主版 1793832 字节，SHA-256 前八位 5a794091；夜版 2199336 字节，c621b67e（FOV 44°）。测试记录真实 draw 的顶点数和绑定缓冲的上传字节，对照烘焙顶点 SHA-256，另回读 GPU 整帧。主版 13586 个三角形中 11024 个旋转；同页 v1 → v2 仅下载 9 个场景块，改为 16658 个三角形。状态 20、相位 34° 保持，整帧摘要前八位 f220164c → 49c60719，角度和帧摘要随输入时点变化。见 `build/web/models/webgpu-models.json` 与 `webgpu-model-{main,night,cold}.png` |
| 模型失败与离线 | 浏览器首启缺包、截断、超限、摘要匹配但顶点 NaN 均失败，无备用入口；同页拒绝签名有效但存在无穷顶点、材质码错误、行为目标错误的版本以及模拟 GPU 资源分配失败，均保持 v2 旧帧。断开更新源重启，恢复夜间顶点并从 30、0° 开始。另测复用打包目录、非法路径和坏包保持旧输出，见 `build/web/base-gate.log` 和 `build/web/models-test.log` |
| 模型发布互通与尺寸 | 实际 `publish-bundle.ps1` 签发 v2，分别构建带公钥的 main、night，选中 10 / 12 个分块，断开更新源后重启和联网画面一致。见 `build/web/models/webgpu-graph-published.json`。DPR 2、428×926 视口的 1920×1080 横版和 1206×2622 竖版帧缓冲为 856×482、852×1852，见 `build/web/models-display.log` |
| 连续绘制、暂停和恢复、纵向布局 | `build/web/webgpu.png`、`build/web/webgpu-mobile.png`（390×844 视口，非手机真机） |
| Web Audio | 内置两条音效分别为 5952、7296 帧。测试用例给每个声部插入零增益输出，未改系统音量；换库后 AnalyserNode 在静音前同时测得旧声部峰值 0.0625、0.03125 和新声部 0.125，旧声部自然结束。覆盖 8 声部限制、pagehide 事件、设备异常、越界/重复 ID、截断、坏摘要和离线恢复。见 `build/web/web-audio.json`；这不是扬声器实听验证 |
| 行为输入与 GPU 回读 | 真实点击进入 20、右键进入 30、120 tick 超时恢复 10，空格回到 20。主包 v1 → 夜间 v2 仅传 `97aab011…` 一个场景块；相位均为 6°，着色 34D399 → A855F7，抬升 0.35 → 0.70，其他三处静态样点不变。本次整帧 SHA-256 前八位 63107af0 → 2a9a40db（输入时点影响相位和摘要）。见 `build/web/behavior/webgpu-behavior.json`、`webgpu-behavior-{main,night,cold}.png` |
| 行为事务与离线 | 11 组已签坏表或空几何、注入 GPU 分配失败，均保留 v2 旧帧。更新源离线重启恢复夜间初态 30、相位 0；减弱动态效果时按 2 仍进入 20。删除当前 ID、改变 key 分别重置到 30、10。独立 BE2 v3 在 BE1/3/5 更新时保留状态 20，拒绝非法目标 v4，回到 10 后使用新 BE1 颜色 010203。见 `build/web/webgpu-behavior-independent.json` |
| 行为一致性 | Web 执行的完整 BE2 与烘焙结果逐字节相同，主场景 SHA-256 前八位 63ab52d4。真实发布工具签发 v2，main 和 night 各拉取 4 块，断开更新源重启均恢复，见 `build/web/behavior/webgpu-graph-published.json`。Node 全部 14/14，其中行为 6 项；`tests/player_behavior.test.wang` 解释器、原生各 4/4，覆盖共享整数向量 |
| BTX2 选择性切换 | BE4 主包 v1 → 夜间 v2 只传一个贴图块。以纯黑/纯白第二层的 GPU 全帧差分作覆盖掩码：22352 个像素变化，全部位于第二层覆盖的 22352 个像素内，掩码外 0。峰顶 RGB 164/79/23 → 31/165/58；主方块、小方块和地面样点不变。整帧 SHA256 前八位 0f5bf9a8 → f50aa5e3，断开更新源重启仍是 f50aa5e3。见 `build/web/layers/webgpu-layers.json`、`webgpu-embedded.png`、`webgpu-layers-night.png` |
| BTX2 失败与边界 | 9 组签名坏包，包括合法单层图搭配二层场景（BPK1、BPK2）、三角形绑定不一致、保留码、层数/尺寸/长度错误。均保留旧画面且未增加上传次数。故意写入签名有效但配对不符的离线记录，重启拒绝，改用内置值；v4 恢复。另验证第 64 层采样、spin 与 tint 独立、每次提交仅一次 draw、启动拒绝内置缺层或独立源。Node 边界用例含 262 个合法码、总像素上限。经典包另验 BE3 动态装入 64 层后 BE2 仍拒多层场景 |
| BTX2 真实发布 | 用发布工具签发 `layers.graph.json` v2，实际构建主包和夜间包，加载各自所选的四块资源，重启断开更新源后两包画面均与联网时一致。见 `build/web/layers/webgpu-graph-published.json` 和 `webgpu-published-{main,night}.png` |
| BPK2 限制 | Node 5/5，涵盖 262144 / 262145 字节、512 / 513 节点、32 / 33 引用、菱形、前向引用及未选资产冲突。Edge Worker 拒绝 10 组错误输入，未提交坏代；删除离线副本后仍拒旧版本，同摘要修复没有重新下载块 |
| BPK2 按组更新 | 156531 字节签名目录中，quiet 只下载、缓存 3 块，跳过仅供其他组使用的贴图及音频。默认 main v5 → night v6 只下载 1 个 RGB 块；整帧 SHA-256 前八位 a5768abc → 3592cb2a，两个选择器各自离线恢复。见 `build/web/webgpu-graph.json`、`webgpu-graph-quiet.png`、`webgpu-graph-night.png` |
| BPK2 发布互操作 | `assets/player.graph.json` v2 签发，实际 quiet 包拉取 3 块、night 包 4 块，同源同密钥均能离线复验且截图与联网时一致。单独离线烘焙还验证了两组各 36 个旋转顶点的颜色 F45B40 / 3B91FF，内置单帧静音 / 两条音效。见 `build/web/webgpu-graph-published.json`、`webgpu-published-quiet.png`、`webgpu-published-night.png` |
| BE4 可选音效 | 第五行音效依赖缺块后只补尾块；坏 BAK1 使整组拒绝，保留旧帧。五行升级、离线重启、四行回滚至内置音效均实测，见 `webgpu-bundle.json` 的 offlineCue、revertedCue 和 newCue |
| 内置贴图 | 无更新源首启（`updates.json` 为 null，未请求任何清单）。对同一姿态帧回读 GPU，8×8 包内纹理与 1×1 白图的整帧 SHA-256 前八位分别为 3f6fd483、23bdee0d，见 `build/web/webgpu-embedded.png` 和 `build/web/webgpu-texture.json` |
| 更新、缓存、降级 | 测试服务仅替换 updates.json，使用内存生成的临时密钥；v2 绿色、暂停时无需刷新热更 v3 紫色，见 `build/web/webgpu-v2.png`、`build/web/webgpu-v3.png` |
| BE4 断点恢复 | v2 尾块 404、非法摘要、超长及故意损坏的缓存块均已测。重启只请求缺少的 1 块，v2 在线和更新源断网后的整帧摘要前八位均为 58f2dec4。灰度 0、版本冲突、非法签名和目录、坏网格/纹理、注入 GPU 准备失败均保留旧版本 |
| BE4 原子回滚 | v3 重新发布 v1 内容，GPU 帧摘要前八位恢复为 2a6ce15b。记录实际 draw 的颜色、三角形数、贴图宽度，仅出现 16071730/65536/256 与 6612550/20/2 两组。废块清理后仅保留 2755 字节，下一次切换保留非零角度。见 `build/web/webgpu-bundle.json`、`webgpu-bundle-v1.png`、`webgpu-bundle-v2.png`。另用发布工具和带公钥的 `-Bundle` 包联调，v47 四项同时生效，见 `build/web/webgpu-bundle-published.png` |
| 场景更新 | 同页面 32→20 个三角形，见 `build/web/webgpu-scene.png`；跨通道、摘要错误、长度错误、NaN、超限、非整数颜色及错误旋转标志保持旧帧；场景更新源断网后重新启动可用。另测 65536 个三角形传输上限并确认保留角度（零面积填充，非性能测试） |
| 纹理驻留与换入 | 点击暂停保留非零角度，再替换黑图；同哈希新版本无额外上传；2048×2048 上限成功，超出 1 字节拒绝。贴图错误覆盖通道、签名、旧版、同版本冲突、摘要、魔数、头部、尺寸、截断和尾部多余数据 |
| GPU 回读 | 仅在测试中为 WebGPU 交换画布添加 COPY_SRC，以 copyTextureToBuffer + mapAsync 回读 bgra8unorm。透明黑与白色缺省全帧相同；半透明黑使旋转节点采样 RGB 从 76/8/183 变为 38/4/91，静态节点不变。纹理 v3 换入、坏包被拒和更新源离线重启的整帧 SHA-256 均为 `950b858841116de4999f071b4bc1b0fb7b75b3674b72d3216228c5eb2b657560`。证据 `build/web/webgpu-texture.json`、`build/web/webgpu-texture.png` |
| 发布脚本互操作 | 另以 `tools/cook-scene.ps1`、`tools/cook-texture.ps1` 生成场景和纹理，`tools/publish-player.ps1` 签发 BE5 v41、BE3 v9（8×8）、BE2 v13 及 BE1 v42（颜色 27B7FE），本地 HTTP 服务及带公钥的 HTML 包直接验收，见 `build/web/webgpu-published.png` |
| 错误分支 | 摘要、长度、签名、末尾换行、版本越界、旧版本和更新源断网均保留 v2 像素；注入断网预期出现 ERR_INTERNET_DISCONNECTED；缓存损坏能阻止降级、恢复可信数据。禁用 navigator.gpu 出现可见错误 |

`tests/player_geometry.test.wang` 解释器 2/2。Wang 补齐 Cranelift 数学函数后 `--native` 也通过 2/2。另用 MSVC + Windows SDK NuGet 运行 `wang build-cpp web/player.wang --mode app --no-plugins`，1077 个浮点数和格式头与解释器 stdout 逐字节相同。

以下为旧版离线清单探针记录，**不是**上述玩家的验收方式。旧探针仍用于原始 Wang playground 包。

## 1. 交付文件

| 文件 | 作用 |
|---|---|
| `src/webgpu/webgpu_probe.wang` | 纯 Wang，产出确定性 web 验证清单文本；零全局可变状态 |
| `tests/webgpu_probe.test.wang` | 解释器 + native 双套件契约测试 |
| `web/validate.mjs` | Node 脚本：离线查三件套 + bundle 结构 + wasm 魔数；浏览器可用时查 WebGPU，不可用 SKIP |
| `docs/webgpu-web-validation.md` | 本文件 |

未改动任何既有文件（含 `docs/interface-lock.md`）；未做 git 写操作。

## 2. 只读调查结论（先于实现）

### 2.1 `wang build --target wasm` 与产物

`wang build --help` 原文关键行：

```
      --target <TARGET>              `native` (wang2cpp + C++ compiler) or `wasm` [default: native]
  -o, --out <OUT>                    Output directory
```

实现位于上游 `crates/wang-core/src/wasm_bundle.rs`：写 `bundle.json`、`wang_wasm.wasm`、`index.html`。实测 `wang build examples/hello.wang --target wasm` 还多写一个 `wang.pack.json`（`format: wang-pack/1`, `target: wasm`），属附加打包元数据；验证器只强制检查前三件套。

`bundle.json` 实测结构：顶层 `format: "wang-bundle/1"`、`entry: string`、`files: [{name, source}]`。`index.html` 内联 `const bundle = {...};`，再 `fetch('wang_wasm.wasm')` 取运行时。运行时宿主导入只有 `wang_host_print` / `wang_host_now_ms`（`crates/wang-wasm/src/lib.rs`）。

### 2.2 WebGPU 绑定缺口（确认存在，不是猜测）

- 上游 `crates/wang-wasm/src/lib.rs` 只声明 `wang_host_print(ptr, len, is_err)` 与 `wang_host_now_ms()` 两个 import。**没有** `navigator.gpu` / `requestAdapter` / `requestDevice` / `GPUDevice` / `GPUCanvasContext` 任何绑定。
- 上游 README：`wangui` 是独立 Rust crate；Wang 的 wgpu/WebGPU 层标 `[planned]`。
- BlackEngine 侧 `src/graphics/webgpu.wang`：`linked() == false`，`open_error() == graphics: backend "webgpu" not available in this build`，`host_gpu_bridge_missing()` 写明 `wasm host has no GPU bridge (has_gpu=false)`。
- `src/platform/backend_web.wang` 标 `[partial]`；`docs/web.md`、`docs/platforms.md` 同为 `[blocked]`。
- 全仓 `Select-String` 搜 `WebGPU|webgpu|navigator.gpu|requestAdapter|GPUDevice|GPUCanvasContext`：命中均为文档/后端状态文本，无任何宿主 GPU 桥实现。

结论：浏览器侧 WebGPU 能力只能由 `web/validate.mjs` 在 JS 里探测；Wang 程序本身不能申请 adapter/device。清单里的 `gpu=` 行是**待检查项**，不是"GPU 可用"声明。

### 2.3 仓库现状

BlackEngine 原先无 `web/` 目录、无 JS 文件（新增 `web/validate.mjs` 后才有）。已有 `src/web/web_smoke.mjs`（Node 无浏览器冒烟）和 `src/web/demo_web.wang`（软件单帧 wasm 入口），本次未改动。

## 3. 清单格式与契约

`wang run src/webgpu/webgpu_probe.wang` 输出（LF，末行一个换行，共 410 字节）：

```
BE-WEBGPU-CHECKLIST=1
bundle_path=build/wasm
canvas=320x180
file=index.html:min=1:contains=wang_wasm.wasm,const bundle
file=wang_wasm.wasm:min=8:magic=0061736d
file=bundle.json:min=2
bundle_format=wang-bundle/1
bundle_entry=nonempty
bundle_files=nonempty
gpu=navigator.gpu
gpu=requestAdapter
gpu=requestDevice
gpu=canvasContext
feature=depth-clip-control
feature=texture-compression-bc
feature=timestamp-query
```

- 字段无双引号（Wang 字符串字面量不能转义引号），`key=value` 逐行解析。
- `file=` 行以 `:` 分字段：`name`、`min=` 最小字节数、`magic=` 首 4 字节十六进制、`contains=` 逗号分隔子串。
- `gpu=` / `feature=` 仅在浏览器环境检查；无浏览器一律 SKIP。
- 二次生成同字节：`run1 bytes=410 run2 bytes=410 identical=true`（Node `execFileSync` 两次取原始 Buffer 比较）。
- 零全局可变状态：文件没有顶层 `var`/全局可变对象；`default_config()` 每次返回新 `WebGpuProbeConfig`，新 `List<string>`。测试 `no_global_mutable_state` 对返回列表 push 后确认新配置不受影响。

## 4. 已验证（全部本机实跑）

Wang 编译器：`C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe`

### 4.1 静态检查 / 双测试

```
& $w check src\webgpu\webgpu_probe.wang
exit=0
ok: 1 module(s), 5 function(s), 1 struct(s)

& $w test tests\webgpu_probe.test.wang -j 1
exit=0
running 6 test(s) with 1 thread(s)
test checklist_file_contract ... ok (0 ms)
test checklist_gpu_contract ... ok (0 ms)
test custom_config_checklist ... ok (0 ms)
test default_config_fields ... ok (0 ms)
test deterministic_checklist ... ok (0 ms)
test no_global_mutable_state ... ok (0 ms)

result: 6 passed, 0 skipped, 0 failed, 6 total

& $w test tests\webgpu_probe.test.wang --native -j 1
exit=0
native: 6 passed, 0 failed, 0 unsupported, 1 file(s)

node --check web\validate.mjs
exit=0
```

### 4.2 真 wasm 构建 + 验证器

```
& $w build "C:\Users\14170\Desktop\Code\neko233-Projects\wang\examples\hello.wang" --target wasm -o $env:TEMP\be-webgpu-validate
exit=0
wang wasm: wrote C:\Users\14170\AppData\Local\Temp\opencode\be-webgpu-validate (bundle: 1 module(s), runtime: 1269 KB)
wang wasm: serve it with `python -m http.server -d ...` and open http://localhost:8000

产物：bundle.json 301 B / index.html 10595 B / wang_wasm.wasm 1299515 B / wang.pack.json 133 B
```

`node web\validate.mjs <目录> <目录>\web-checklist.txt` 与省略清单走内置默认值，两次均 `exit=0`：

```
PASS | file index.html | 10595 bytes
PASS | file wang_wasm.wasm | 1299515 bytes
PASS | file bundle.json | 301 bytes
PASS | bundle.json format | wang-bundle/1
PASS | bundle.json entry | hello.wang
PASS | bundle.json files | 1 module(s)
PASS | bundle.json entry resolves | hello.wang
PASS | index.html inline bundle | 1 module(s), format=wang-bundle/1
PASS | index.html wasm fetch | wang_wasm.wasm referenced
SKIP | browser WebGPU | no Playwright installed — browser checks skipped
...（gpu navigator.gpu / requestAdapter / requestDevice / canvasContext、3 个 feature 全 SKIP）
SUMMARY: 9 PASS, 0 FAIL, 8 SKIP
validate: OK
```

反向验证（证明检查不是写死的）：复制产物到 `%TEMP%\be-webgpu-validate-bad`，把 `wang_wasm.wasm` 第 2 字节改成 `ff`，魔数变 `00ff736d`：

```
FAIL | file wang_wasm.wasm magic | expected 0061736d, got 00ff736d
SUMMARY: 8 PASS, 1 FAIL, 8 SKIP
exit=1
```

魔数 `0061736d` 另由上游资产文件 `crates/wang-core/assets/wang_wasm.wasm` 前 8 字节 `0061736d01000000` 复核。

## 5. 旧版探针的未验证 / 阻塞 / 计划（历史记录）

- **浏览器真机 WebGPU：未验证。** 本机 `node` v24.19.0；`playwright` / `playwright-core` / `puppeteer` 动态 import 全部 `ERR_MODULE_NOT_FOUND`。`validate.mjs` 走 SKIP 路径，不伪造 PASS/FAIL。OpenCode 内置 browser 工具可用，但本次未启动本地 HTTP 服务并用真浏览器跑 wasm 页面，故不宣称已验证。
- **真 WebGPU 后端（adapter/device/swapchain/WGSL 提交）：[blocked]** 缺 Wang 运行时 GPU 桥；`backend_web.wang` 为 `[partial]`，`graphics/webgpu.wang` 显式 `linked() == false`。属上游 + 引擎侧后续工作，不在本文件范围。
- **canvas present / 输入事件：[blocked]** 同因宿主桥缺失（见 `docs/web.md` §8）。
- **wasm 实时动画 / 640×360：[blocked]** 解释器性能预算不足（历史实测 320×180 端到端 17.42 s，见 `docs/web.md` §6）；本任务只做离线清单校验，未跑渲染帧。
- **`feature=` 项语义：** 报告 adapter 是否暴露该可选 feature；缺失记 SKIP 而非 FAIL，避免把可选能力误判为错误。

## 6. 复现步骤

```powershell
$w = "C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
$out = "$env:TEMP\opencode\be-webgpu-validate"

& $w run src\webgpu\webgpu_probe.wang                       # 看清单
& $w check src\webgpu\webgpu_probe.wang
& $w test tests\webgpu_probe.test.wang -j 1
& $w test tests\webgpu_probe.test.wang --native -j 1
node --check web\validate.mjs

& $w build "C:\Users\14170\Desktop\Code\neko233-Projects\wang\examples\hello.wang" --target wasm -o $out
# 把 wang run 的 stdout 落为 $out\web-checklist.txt（须原始字节，避免 PowerShell UTF-16 重定向）
& $w build "C:\Users\14170\Desktop\Code\neko233-Projects\wang\examples\hello.wang" --target wasm -o $out
node -e "const {execFileSync}=require('node:child_process');const fs=require('node:fs');fs.writeFileSync(process.argv[1],execFileSync(process.argv[2],['run','src/webgpu/webgpu_probe.wang']))" "$out\web-checklist.txt" "$w"
node web\validate.mjs $out "$out\web-checklist.txt"
node web\validate.mjs $out "$out\missing.txt"              # 内置默认值路径
```
