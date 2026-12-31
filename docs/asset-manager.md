# blackengine-asset Manager

`packages/asset-library/src/Manager.wang` 是纯 Wang、宿主驱动的 YooAsset 3.0.7 风格资源包管理器；`packages/asset-library/smartpack/src/SmartPack.wang` 是确定性的智能分包 / AB 包规划器。模块不偷偷做 I/O、网络、线程或读时钟，方便 VM、native AOT、WebGL 单线程宿主和微信小游戏共用同一套协议。

## 管理器（`Manager.wang`）

```wang
import "packages/asset-library/src/Manager.wang" as asset;

const mgr = asset.Create("HostPlay"); // EditorSimulate / OfflinePlay / HostPlay / WebPlay
if (!asset.Initialize(mgr, builtinManifest, cachedManifest, remoteManifest)) { ... }
const h = asset.LoadAsset(mgr, "scenes/main");
const dl = asset.CreateDownloader(mgr, "https://cdn.example/game", "dlc", 4, 2);
while (true) {
    const task = asset.DownloaderNextTask(mgr, dl);
    if (task < 0) { break; }
    // 宿主下载 asset.DownloaderTaskUrl(mgr, dl, task)，成功后：
    asset.FinishDownload(mgr, dl, task, true, bytesDone, sha256, "");
}
if (asset.CommitPending(mgr)) {
    // 下一次 LoadAsset 使用新版本；旧句柄在 Release 前保持旧代版本。
}
```

覆盖范围：

| YooAsset 3.0.7 场景 | Manager API |
| --- | --- |
| 四种运行模式 | `Create` + `Initialize`；编辑器/离线/主机/Web 选择不同清单 |
| 版本清单与更新 | `CompareVersion`、`CheckRemote`、`ActiveVersion`、`PendingVersion`、`NeedsUpdate`、`CommitPending` |
| 资源清单与依赖图 | `AddBundle` / `AddAsset`、`ValidateManifest`（重复、缺失依赖、成环、哈希校验） |
| 加载与引用计数 | `LoadAsset`、`ReleaseAsset`、`IsLoaded`、`RefCount`、bundle 闭包引用与 `UnloadUnused` |
| 标签筛选与下载 | `CreateDownloader(urlBase, tag, maxConcurrent, retry)`、`DownloaderNextTask`、`DownloaderProgress`、`CancelDownloader` |
| 网络重试与完整性 | 失败按 `retry` 重新入队；成功校验 SHA-256 与字节大小；`InvalidateBundle` 标记损坏 |
| 缓存与修复 | `MarkBundleReady`、`InvalidateBundle`、`ClearCache(keepBuiltin)`；坏包重新创建 downloader 即可修复 |
| 原始文件（RawFile） | `AddRawFile`、`RawFileCount`、`RawFilePath`、`RawFileBundle`、`RawFileReady` |
| 事件与诊断 | `EventCount` / `Event`：初始化、资源加载释放、bundle 就绪/损坏、下载完成/失败、清单提交 |
| 原子更新边界 | 新清单 `Pending` 期间旧清单继续可加载；所有 pending bundle 就绪后才 `CommitPending` |

边界：SHA-256 与文件读取由宿主提供（`FinishDownload` 的 `actualHash` / `MarkBundleReady`），管理器不假装访问磁盘；HTTP/TLS/CDN 重定向与断点续传字节偏移由宿主 downloader 负责。PlayMode 中没有真机运行库加载器调用，`LoadAsset` 返回稳定句柄，由宿主绑定实际 GPU/音频对象。

## 智能分包（独立 SmartPack 子模块）

```wang
import "packages/asset-library/smartpack/src/SmartPack.wang" as SmartPackModel;

const cfg = SmartPackModel.DefaultWeChatConfig(); // Main 4 MB / 单包 4 MB / 总包 30 MB / 最多 16 包
const plan = SmartPackModel.Plan(specs, cfg);
if (plan.Ok) { const json = SmartPackModel.PlanJson(plan); }
```

- 输入 `AssetSpec { Address, Size, Group, Kind, Order, Deps, Tags }`；`Kind` 为 `core | dlc | stream | hot | remote | independent`。
- **依赖校验**：重复地址、缺失依赖、依赖环、非法名称统一拒绝；跨 bundle 依赖生成 `Deps` 闭包。
- **自动 AB 分包**：按 `(Kind, Group)` 聚合，超过 `BundleLimit` 自动拆成多个 bundle；普通 DLC/Stream 用 FFD 稳定装入 `pkg1..pkgN`，单包不超 `PackageLimit`。
- **首包与独立包**：`core` 只进 `main` 且不得超过 `MainLimit`；`independent` 独立成 `indep` 包并受首包上限约束。
- **边玩边下**：`stream` 资源输出 `StreamOrder`（按 `Order` 升序、地址稳定排序），导出/宿主可按 `plan.StreamOrder` 逐块预热；`hot` / `remote` 进远程包，不计入本地总包体积。
- **平台预算**：`DefaultWeChatConfig`（4/4/30 MB）、`DefaultDouyinConfig`（4/4/20 MB）、`DefaultWebConfig`、`DefaultDesktopConfig`；任意超限在 `Plan.Ok=false` 时带稳定错误，不生成半成品。
- **确定性 JSON**：`PlanJson` 输出 `blackengine.assetplan/1`，含 packages、bundles、deps、assets 与 streamOrder，可交给工程导出器生成微信 `game.json.subpackages`、CDN 上传清单和按需加载表。

历史实测（旧路径及旧版本，仅保留历史记录）：`Manager.test.wang` 5/5 VM+native，`SmartPack.test.wang` 4/4 VM+native，原 `Library.test.wang` 2/2 VM+native；合计 11/11。当前独立 SmartPack 的原有 5 个用例在官方 Wang 1.0.11 下分别通过 Source VM、WBC、native（15 次执行）；原规划器源文件字节不变，测试仅进行 70 处官方导入别名重构。模块测试入口及边界见 [SmartPack README](../packages/asset-library/smartpack/README.md)。真实微信开发者工具 / CDN 断网重试仍需在工程导出器中接线后验证，本模块不冒充真机结果。
## 导出器接线（微信小游戏）

`minigame/asset-plan.mjs` 消费 `PackPlanJson` 的 `blackengine.assetplan/1`：

- 项目根放 `assets/asset-plan.json`，`tools/mini-game.ps1` 会校验为普通文件、限制 1 MiB，并写入 `stage/export.json` 的 `assetPlan`。默认 `-WriteAssetPlan` 开启：导出器先按依赖图生成 SmartPack 计划并回写 `assets/asset-plan.json`，同时用于本次导出（round-trip digest 不变）。
- 依赖图放项目 `assets/asset-plan.graph.json`（可选，≤1 MiB 普通文件），条目为 `{address, group, kind, order, deps}`；`buildSmartPlan` 校验地址、重复、未知依赖和环，按 `(kind, group)` 聚合、超包上限切 chunk、FFD 装入 `pkgN`，`core` 优先进 `main`，`remote/hot` 进 `remote`，`independent` 进 `indep`，并输出稳定 `streamOrder` 与 bundle `deps`。
- `minigame/package.mjs` 一旦读到 `assetPlan`，使用计划内 `pkgN/main/remote` 分配覆盖默认 FFD；导出 key 映射：`atlas`、`atlasBytes`、`gameplay`、`scene` → 同名地址，`audio:<id>` → `audio/<id>`，`hd:<i>` → `hd/<i>`，`host:<name>` → `host/<name>`。
- 计划必须覆盖所有可移动导出资源；`remote` 配置与计划 `package=remote` 双向一致，否则导出直接失败。`wechatSubpackages()` 可生成 `game.json.subpackages`，`streamSchedule()` 给出 `streamOrder` 的边玩边下顺序。
- 当前完整导出（非 `assetsOnly` 热更新路径）在使用显式或生成的 active plan、任何输出文件写入之前调用 `validateExactExportPlan`：重新解析原始 plan，必须精确覆盖每个可移动实际 Buffer，禁止多余/缺失/重复资产、标注 size 与实际长度不一致、remote 集合不一致、bundle 成员或汇总不一致；使用非负安全整数的 checked sum，复核 main/local/remote 元数据，main 按当前 independent-export 标志一致计算（独立包未启用则折入 main）。保留 `placementFor` 部分元数据查询、旧 `packages` 计数字段两种生成语义及 `assetsOnly` 有意部分热更新路径，不引入 schema 迁移。这里只核对可移动源数据元数据，不是实际包/归档大小、首次可玩字节、网络、平台上传或真机。
- Node v26.15.1 本地实际 `asset-plan.test.mjs` 原 4+新 2 = 6/6；`package.test.mjs` 只运行 3 个命名用例：原显式 placement 用例（旧占位 size 修正为同一临时基线导出的真实长度，原 placement/inspect 断言不变）、原生成 plan roundtrip、旧样式 stale size 拒绝且无输出文件/writePlan：3/3，均无失败/跳过，owned scratch 清空。回执 `d38d1af6d72a14f31e285d182de2026dba7083400272cd187826f596143a1002`。未执行其他 package/platform 全量测试。
- 回归：`node --test minigame/tests/*.test.mjs`，历史该阶段 minigame 全量 98/98 通过；`tools/test-mini-game.ps1` Windows 实跑通过（26 项拒绝用例，含默认自动生成 plan 摘要一致校验）。

## 小游戏运行时 Manager（JS 桥接）

- `minigame/runtime/asset-manager.js`：`packages/asset-library/src/Manager.wang` 的 JS 对应实现，导出 `createManager/compareVersion/normalizeManifest/PLAY_MODES`；支持四种 PlayMode、`be.remote-manifest/1` 与扩展 manifest、版本比较、Pending/CommitPending、bundle 依赖闭包与引用计数、标签下载器（并发/重试/大小+SHA-256 校验）、RawFile、事件日志、`MarkFileReady/MarkFileInvalid` 宿主桥。
- 已接入 `minigame/runtime/runtime.js`：`createRemote` 创建 Manager，清单加载时初始化，缓存命中/下载成功后 `MarkFileReady`，校验失败/过期 `MarkFileInvalid`；`start()` 返回对象新增 `manager` 字段（`stats()` 保持原形状兼容）。
- 已随 `hosts` 打包到导出包，`minigame/tests/asset-manager.test.mjs` 当前覆盖 9 项本地合成单测；`verify-package.mjs` 白名单同步允许 `asset-manager.js` 与 `pkgN/assets` 音频。
- 当前修复：`FinishDownload` 成功校验后只按下载任务创建时捕获的 bundle name/hash 标记就绪，不从变化后的 Pending/Active manifest 重新取 hash。V2 下载完成时若 V3 同名 bundle 内容已更改，不得把 V2 校验通过误当 V3 可用；V3 若移除了旧名称，也不应抛异常。旧的已验证 hash 保留为自己的缓存标记，只有 V3 自己校验通过才能提交。旧源两个命名回归实际复现（错误提交成功，以及读取未定义 bundle 的 hash 抛出 TypeError），回执 `952d0188d178a7a2e9c194f6b7168290153907f25486fcf80dc0bd9ff6d3c9d9`；同一测试文件原 7 + 新 2 在唯一修复后 Node v26.15.1 实际 9/9，回执 `f1d77d0beda334f0329e1bef77221f769ef5a13fc5ea4fc7a3f4a5fae44cf916`。运行 `node --test minigame/tests/asset-manager.test.mjs`。仅合成已验证 hash/size 下载任务，不含真实 CDN/网络、平台打包/提交或实际游戏；无 hash 的历史语义、重试 attempt 身份和跨版本 asset handle 引用归属另行处理，未宣称修复。

## 小游戏远端清单与 CDN 热更新（P2 增强）

- `minigame/settings.mjs`：`remote` 新增 `manifest` 布尔项，默认 `true`；导出配置写入 `{baseUrl, cache, assets, manifest}`。
- `minigame/package.mjs`：导出时在 `remote/manifest.json` 生成 `be.remote-manifest/1`（`version` 为全部文件 `path\0size\0sha256\n` 的 SHA-256，`files[name] = {size, sha256}`）；`inspect` 强制校验清单与远端文件逐一匹配，漂移/缺漏即拒绝。
- `minigame/runtime/runtime.js` + `runtime/sha256.js`（纯 JS，无 Node/WebCrypto 依赖）：启动先取 `manifest.json`（失败时仅回退同一个完整 configured `baseUrl` 对应的本地上一版清单并标记 `manifestOffline`），资源按 `entry.sha256` 校验缓存命中；命中直接复用，过期/损坏则带 `?v=<hash前12位>` 重新下载并做大小+SHA-256 双重校验（不一致重试一次后失败），写回缓存并统计 `updated/cacheHits/downloads/errors/manifestVersion/manifestOffline`。`manifest:false` 保持旧逻辑与旧统计形状；历史 `{baseUrl,cache,assets}` 三键配置仍兼容。
- 当前清单缓存身份：`baseUrl` 运行时同导出器上限 512 个 code units，使用其完整已正规化配置字符串的 UTF-16LE 明确字节序（不依赖宿主 TextEncoder/WebCrypto），现有 SHA-256 得出的 `be_remote_manifest_<64hex>.json` 区分 origin AND path。旧通用 `be_remote_manifest.json` 不再读、不迁移、不删除；首次更新若只有旧缓存，需同一 endpoint 成功在线取得清单后才能断网启动。资源/归档缓存文件名及既有 size/hash 复核不变，同内容仍可以复用；不同端点替换同路径资源以后，另一端点断网可能需要重取其对象，不承诺多端点全部缓存常驻。不是服务端签名、密码学信任或真实网络保证。
- 实际：原始 runtime 新命名合成用例在同一 origin 不同路径 B 断网时错误接受 A 的已缓存清单，expected-red 回执 `238d8fafc1da10b06897eb79e4c64cf727b845b604226e3e8ed8996171cfacff`。唯一修复后该原始新增用例与现有 BEAB 本地 loopback 缓存重启用例分别 1/1，通过回执 `2f0cd971dfd14a4f619a903dd46b2cd64eaac40c7ac9497f269c8a09cb227a1c`。同一 host 不同 path 和不同 origin 都拒绝旧未授权缓存且无 init/frame；A 同 endpoint 离线复用，B 自身在线取得后离线复用，不同真实 SHA 与对象字节复核；超长 endpoint 在请求前拒绝。现有 loopback 测试只将逻辑配置与短命本地 TCP 地址分开，保持原断言、仅路由到本地 127.0.0.1，未访问外部服务。不宣称真机、平台、启动耗时、网络安全或全量套件资格。
- 验收 `minigame/tests/verify-hot-update.mjs`：在线 503 重试 → 断网重启 0 下载（仅尝试清单，回退离线缓存）→ 发布新版 HD + 新清单后 CDN 热更新（atlas 缓存命中、HD 重新下载校验）→ 篡改资源哈希被拒绝 → 空缓存断网失败。`node --test minigame/tests/*.test.mjs` 87/87。


## 微信 AssetBundle（BEAB / `be.assetbundle/1`）

`remote.bundle: true` 时导出器把远端逻辑文件封成 WeChat 小游戏可直接下载的 `.assetbundle`（无 WebCrypto / CompressionStream / Node 依赖）：

- 格式：`BEAB` 魔数 + u32 版本 1 + u32 头长度 + ASCII JSON 头 + 拼接 payload；头内按路径排序记录 `offset/size/sha256`，`hash` 为 `path\0size\0sha256\n` 的 SHA-256，解析时立即复算并拒绝篡改、越界、重复或未引用字节。
- `minigame/asset-bundle.mjs` 负责打包；`minigame/runtime/asset-bundle.js` 纯 JS 运行时解析/校验/按条读取，并随 `hosts` 自动进入导出物。
- 导出：按 SmartPack 的 `remote` bundle 分别产出 `remote/bundles/<bundle>.assetbundle`（无 active plan 时复用 SmartPack 默认分类：`remote_boot` 放 atlas PNG/raw，`remote_audio` 放音频，`remote_hd` 放 HD；未分类的剩余文件仍为 `remote_bundle`，显式/生成 active plan 的 bundle 分配不变），`remote/manifest.json` 仍保留逻辑 `files` 并新增 `bundles:[{name,path,size,sha256,files}]`；`version` 同时覆盖归档摘要，发布新归档即失效旧清单。`inspect` 离线复核归档大小、SHA-256、条目与清单一致。
- 运行时：`runtime.js` 按清单定位成员所在 AB，先缓存/下载并校验整个归档（同包并发只下一次），再按成员 SHA-256 解出到用户目录供图片/音频使用；成员缓存命中跳过解包；归档或成员损坏自动重下/重解，断网可用已缓存归档恢复缺失成员。`stats().remote` 形状保持兼容，下载计数按归档计一次。
- 子包/边玩边下：本地分包继续走 `wx.loadSubpackage(pkgN)`，远端与 AB 共用同一 manifest 和 Manager；`remote.cache:false` 仍支持解到临时用户目录。
- 回归：`minigame/tests/asset-bundle.test.mjs` 覆盖格式确定性/篡改拒绝、导出与 `inspect` round-trip、在线一次下载 + 离线缓存重启；全量 `node --test minigame/tests/*.test.mjs` 98/98。
- 当前无 active plan 的 BEAB 分组实际验证：完整导出与同一输入的 `assetsOnly` 热更新产出的 manifest 和三个归档逐字节一致，真实导出器 `inspect` 严格通过、每个归档及成员大小/SHA256 符合真实 manifest。现有显式计划两个测试只把旧 placeholder 元数据换为实际 baseline 文件长度，原归档/篡改拒绝/本地 loopback 在线+离线缓存断言不变，初次运行两项均通过。新增真实导出归档/本地 host mock：manifest+boot 到达后完成首帧，首次普通点击的 bit16 推进下一帧，音频和 HD 回调都未完成；stock HD warm 在首帧绘制后可以请求（首个 fixture 错误期待没有这次请求，保留 raw `ecb27fba05ebc107ec1c39eab17ddf317d6f812a5b22bb58ba2154973658e9e7`）。单独修正 fixture 后新增测试通过，回执 `112eaa9b68fb75aa251f7de618ba951d223bb749dfd1984bae13b703ceeb65a2`，旧两项不重复，总计3个不同的命名测试成功。两可选回调后依次验证原始成员字节及音频/HD ready。未改 runtime；这不是网络/CDN 实际吞吐、首玩时间或尺寸、平台提交、真机/GPU 或全量套件验证。旧无 plan 单一归档的部署若升级需要发布新 manifest 及匹配归档；不变更 explicit bundle 名称和 BEAB 格式。

## Android 设备验证

Android 包的安装和运行验收使用本机配置的 MuMu 或 BlueStacks，不启动 Android Studio AVD/QEMU。Windows 自动优先 MuMu，找不到时使用已配置的 BlueStacks；macOS 使用 BlueStacks Air。设备选择保存在被忽略的 `.env_local/android.json`，解析与离线选路检查分别见 `tools/android/resolve-host.ps1` 和 `tools/android/test-host-resolver.ps1`。

```powershell
pwsh -NoProfile -File ./tools/player.ps1 android -Project ./MyGame -VerifyInstall -OutDir ./build/android/MyGame-verify
```

`-VerifyInstall` 会在所选设备上安装 APK，检查启动与渲染日志、暂停/恢复行为并保存截图。未配置或未启动受支持的设备时，验证会明确失败；不会自动启动 QEMU 或其他 Android Studio 模拟器。

### 纯 Wang 容器 API（`src/assets/AssetBundle.wang`）

- `AbEncode(name, List<AbInput>) -> AbEncodeResult{ok,error,data}`：纯 Wang 生成与 `minigame/asset-bundle.mjs` 逐字节一致的 BEAB 归档；强制安全 `name`/`path`（拒绝 `/abs`、`..`、`a//b`、`.`、反斜杠、空格）、路径排序去重、1–4096 条、上限 4 MB 头。
- `AbParse(bytes) -> AbBundle{ok,error,name,hash,header_len,payload_at,data,entries}`：严格校验魔数/u32 版本 1/头长度/ASCII JSON/排序条目/offset 连续/size 无越界/无未引用尾字节/汇总 hash 与每条 SHA-256；坏输入返回 `ok=false`（自带 JSON 语法预检，不 panic）。
- `AbHas` / `AbRead`：按路径查询与解出（解出时复算 SHA-256）；`AbFile(path,data)` 构造输入；`AbHexToBytes` / `AbBytesToHex` 为测试/工具辅助。
- 实测：`tests/AssetBundle.test.wang` 6/6 解释器 + native AOT；编码结果与 JS 固定向量 372 字节完全一致；Wang 产物经 `minigame/runtime/asset-bundle.js` `openAssetBundle(...).verify()` 验证通过。
