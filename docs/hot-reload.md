# 热重载、Player 字节码与更新预检

## 1. 按任务选择入口

| 目标 | 可用入口 | 验收边界 |
|---|---|---|
| 开发时修改本地玩法 | [受信任的代码预览](native-gameplay-reload.md) | 按平台显式启用。普通 Live 后续只交换资源和设置 |
| 在同一次更新里替换剧情、Timeline 和后处理 | [LivePresentation](#演出资源与项目扩展) | CPU Wang 运行时在指定的 tick 或帧边界切换 |
| 在同一解释器会话验证 WBC 代码换版 | [本地 WBC 回归](native-gameplay-reload.md#wang-功能包的本地迭代) | 验证兼容字段迁移和拒绝后继续执行 |
| 在内存替换预制体或贴图并回滚 | [HotReloadStore](../src/runtime/HotReload.wang) | 见第 9 节，按事件修改运行时数据 |
| 检查 Player 已带的模块及候选 | [`be modules verify` 和 `be modules check-update`](player-modules.md) | 只读预检，成功报告 `compatibilityOnly=true` 和 `installed=false` |
| 验证一个库能否生成与执行 WBC | [独立包的 WBC 复验](player-modules.md#独立包的-wbc-复验) | 受管临时项目，检查库归档并与独立程序的实际输出对照 |

### 演出资源与项目扩展

编辑器工作流沿用 Unity 的资源、组件与刷新操作。底层参考 Epic 公布的 UE6 Scene Graph、可移植组件和事务式执行方向。BlackEngine 把该边界实现为预校验候选、在 tick 边界一起接管。Epic 的路线图目标是 2027 年底提供 UE6 Early Access。 [Unity 资源刷新](https://docs.unity3d.com/cn/6000.0/Manual/AssetDatabaseRefreshing.html) · [Epic UE6 路线图](https://www.unrealengine.com/news/the-road-to-ue-6)

游戏可在启动后随时将 `be.cinematic/1`、`be.director/1` 和 `be.post/1` 文本交给 `LivePresentation`。先调用 `Prepare(expectedRevision, revision, changes)`，再在拥有模拟和渲染状态的宿主安全点调用 `Apply(revision)`。应用时读取最新剧情位置及信号，兼容更新保留相对播放进度，已发出的剧情提示不会重放。资源无效、版本过期或当前剧情状态无法迁移时，旧版本继续服务。[Wang 运行时入口](../src/runtime/LivePresentation.wang)

自定义资源可以用稳定的 `kind` 和 `id` 加入同一批，例如项目自己的相机控制或遭遇战规则。项目实现 `ExtensionValidator`，通过 `PrepareWith` 提供校验逻辑。`Put` 新增或替换，`Remove` 停用对应数据。校验器应是无副作用的纯校验。每次 tick 或渲染准备开始时读取 `generations.Get(activeSlot)`，使用同一代的 `movie`、`post` 和 `Extension(id)`。后处理可用 `PostVolumeReload.Render` 消费已校验的配置，复用现有渲染缓冲和正在播放的闪光。 [可运行示例](../tests/LivePresentation.test.wang) · [后处理入口](../src/render/PostVolumeReload.wang)

项目可用 `BEPRES1` 签发演出资产。macOS Security 和 iOS CryptoKit 接收器已验证项目域、频道、资源完整性和版本检查。正式 Player 的线上渲染、签名代码激活和设备验收仍需接入。开发者可用本地 WBC 换版回归验证自己的字段身份与默认值设计。 [发行演出资源](project-signed-updates.md#演出资源频道)

```powershell
pwsh -NoProfile -File ./tools/be.ps1 test LivePresentation PostVolumeReload CinematicPlayback
pwsh -NoProfile -File ./tools/test-wbc-live-feature.ps1
```

## 2. 当前分发格式与运行边界

[构建入口](../tools/build-wanglib.ps1) 用 `build-lib` 生成 `wanglib/1`，魔数 `WANGWBC1`。WBC 是唯一可分发的玩法代码更新载体。源码和 typed IR 可用于受信本地开发。Full AOT 的原生代码仅随初装或商店整包交付。解释执行与 Hybrid AOT + WBC 都要遵守同一更新边界。

- 编译报告与归档一起核验。看到 `execution.requested=hybrid-aot-wbc` 不能推断归档带有原生段。[ModuleEvidence](../src/runtime/ModuleEvidence.wang) 以真实区段、方法和报告为准。未解析、跳过、零可执行方法、含源码或 native slab 均会阻断更新。
- 用已确认的基础包对照候选。检查应用、平台、编译目标、ABI、入口、模块集合、声明、导入边、选择、元数据和全局布局。被裁掉的库无法由候选重新引入。清单摘要用于发现文件错配。
- 正式线上更新还须验证签名、证书链、受信基线和版本防回退。只允许已签名的 WBC、元数据与资源。禁止下发原生代码段、动态库或 JIT 映像。iOS、iPadOS 和 macOS 的线上更新只允许解释执行，禁止 `PROT_EXEC`、加载下载的动态代码及 JIT。跨运行时对象经 `HandleTable` 传递，布局哈希变化时拒绝迁移。签名 WBC 在线激活、状态交接和设备执行尚未验收。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 modules verify ./Base
pwsh -NoProfile -File ./tools/be.ps1 modules check-update ./Base ./Candidate
pwsh -NoProfile -File ./tools/test-package-wbc.ps1 -Only VFXGraph
```

前两条需要已构建的模块目录。最后一条可独立运行，`build-lib` 以 `Probe` 检验库归档，`build-bin --backend vm` 用相同函数体生成带 `main` 的程序。在仅含可执行 WBC 的目录运行后与源码 VM 比较。macOS M4 上，Release 编译器 `DDB5D058…E77829F` 的 VFXGraph、SRP、APV、Live2D 四个独立样本均一致。

另用 [四库 Player 对照](player-modules.md#四库进入-player-的实际对照) 核验暂存、裁剪和候选兼容性。同一中档工程保留 HUD、仅调整实际使用的库后，预检拒绝恢复已裁掉的 SRP。拒绝发生在安装前，未执行运行中换装。

## 3. 开发时的状态校验

[编辑器状态契约](../src/editor/HotReload.wang) 提供快照、校验、版本记录和轮询。文件变化后的编译、安全点切换与旧模块保留由宿主负责。

`HotCapture` 保存 `HotSnapshot`。`HotStateEq` 对位置 `px/py/pz`、分数 `score` 和实体计数 `entity_count` 分别做数值比较。`HotVerify` 在一致时增加 `reload_count` 并记录耗时，出现漂移时增加 `reject_count`，保留之前的快照与版本。

## 4. 开发时的字段兼容性

`SchemaDiff` 列出字段变化，`Classify` 和 `SchemaCompatible` 将只有函数体变化、单纯新增字段、单纯删除字段归为可兼容。同名字段改类型返回 `incompatible-type`，同时增删字段按可能的改名返回 `incompatible-rename`。这些判断只用于开发期。Player 的 WBC 预检仍要求元数据和全局布局摘要相同。

## 5. 拒绝与恢复

宿主在候选失败时让旧模块继续服务。`HotReject` 记录原因，保留旧版本和快照。诊断候选时先看 `blocked` 和 `unresolvedMethods`，再检查真实导入和编译报告。恢复已裁掉的依赖需要重新构建包含该依赖的基础包。

## 6. 监听配置

`HotConfig` 保存 `poll_ms`、`enabled`、`watch_path` 和 `max_rejects`。`HotPoll` 调用 `io.watch_poll`，返回 `changed` 和 `current`。宿主保存上次的文件状态，控制间隔和连续拒绝后的停用策略。

## 7. 历史开发验证（debug 构建）

以下数据来自早期本地 watcher 和状态契约测试，未在本轮 Release WBC 验收中重测。单独复验状态契约可从仓根运行以下命令。

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
Invoke-BeProcess $w @('test','tests/EditorHotReload.test.wang','--strict','-j','1') 60 -SlotWaitSeconds 30
```

其中热更契约用例 10 个（`tests/EditorHotReload.test.wang`）：快照等值 / 任一字段漂移 / accept 计数 / reject 保留旧快照 / 增删字段原因 / 类型不兼容 / 改名不兼容 / 拒绝原因累积保留版本。

无头运行器（VM）输出：

```
== editor hot-reload dev harness ==
config: poll_ms=200 watch=build/Scene.wang
pre  : pos=-1.199999,0.500000,0.300000 score=10 entities=4
post : pos=-1.199999,0.500000,0.300000 score=10 entities=4
verify accept: ok=true reload=1 reject=0 verify_ms=0
reject scenario: post=pos=0.000000,0.500000,0.300000 score=11 entities=5 ok=false reject=1 version kept=v1 verify_ms=0
schema: body=compatible-body add=compatible-add-field drop=compatible-drop-field type=incompatible-type rename=incompatible-rename
status: reload=1 reject=1 version=v1 status=rejected
```

### 单次真实换装（宿主 watcher）

- 一次源文件改动 → 一次 `published new program`，重建 + 发布约 **4–5 ms**（debug 构建）。
- 换装后保留三元组实测：`px=-1.2, py=0.5, pz=0.3, score=10, entity_count=4`，未被重置。
- 不兼容换装实测错误文本（`score` 由 int 改 string）：

```
[wang] hot-swap rejected: `score`: expected string, found int; old module kept serving
```

  拒绝后旧模块继续输出旧逻辑旧值，进程存活。

### 批量循环稳定性（50 次实测，debug 构建）

引擎契约层在单进程内基准；端到端真实换装由宿主 CLI watcher 在同一前台子进程内驱动 50 轮。

**A. 端到端真实换装（宿主 watcher，50 轮，单进程前台受控）**

- 发布计数 **50 / 50**，拒绝 **0**，进程未崩。
- 换装延迟（宿主自测量 `reload_start → publish`，ms）：

| min | P50 | P99 | max |
| --- | --- | --- | --- |
| 4 | 5 | 7 | 7 |

  分布：4 ms ×6，5 ms ×21，6 ms ×18，7 ms ×5。

- 内存采样（宿主进程，MB，2 位小数）：

| 采样点 | WorkingSet | Private |
| --- | --- | --- |
| r10 | 13.68 | 3.34 |
| r20 | 13.89 | 3.62 |
| r30 | 13.90 | 3.62 |
| r40 | 13.92 | 3.64 |
| r50 | 13.92 | 3.64 |

  WorkingSet 前 20 轮涨 0.21 MB 后走平；Private 涨 0.30 MB 后稳定在 3.62–3.64 MB，末两点持平，**未见单调增长**。
- 换装后状态保留：末轮心跳 `score=10 entities=4`，未被重置；`px/py/pz` 为类型未变的 `hot var`，按字段名迁移保留。

**B. 引擎契约层（单进程内基准 `src/editor/BenchHotreload.wang`）**

- 50 轮 × 每轮 500 次「快照 → classify → diff → 逐位 verify/accept」；accept=25000，reject=0。
- 每轮（500 次内层）块耗时：P50 242 ms，P99 341 ms，min 191 ms，max 342 ms（这是内层批量块耗时，不是单次换装成本；单次换装成本见 A 层）。
- 分配代理（累计快照对象数）：r10 10000 / r20 20000 / r30 30000 / r40 40000 / r50 50000；当时记录 `gc.collect()` 回收 0。该计数不能证明没有内存泄漏。

**复测过程记录**：首轮 harness 用 temp 文件 + `Move-Item` 换装，文件在改名瞬间缺失，watcher 轮询读到 `cannot open ... os error 2`，4 轮漏触发（46/50）；改直写原文件后达到 50/50。漏触发是 **harness 文件写竞态**，不是装载器缺陷：旧模块持续服务、无拒绝、无崩溃。

## 8. 验证范围

上节的 50 次前台循环只反映当时的本机 debug 构建。Release 长跑、编辑器窗口内的切换、熔断策略和嵌套对象迁移都需独立验证。普通 Player 不会自动寻找或装载旧的 `.whm` 和 `.wanglib` 侧车文件。

## 9. 运行时资源替换与回滚

本节覆盖启动后新增 prefab、修改实例字段与变换、替换内存中的图片资源。这些操作不需要换装代码。

### 9.1 状态模型与硬约束

`HotReloadStore` 由调用方显式传入，跨调用的状态保存在该对象中。

| 字段 | 类型 | 含义 |
| --- | --- | --- |
| `prefabs` | `List<Prefab>` | 名字 -> prefab 定义（模板：`sprites` 列表） |
| `instances` | `List<Instance>` | 活实例列表；每实例持有模板 sprite 的副本 |
| `assets` | `List<AssetEntry>` | 名字 -> `image.Image` |
| `snapshots` | `List<StoreSnapshot>` | 版本化快照栈（LIFO） |
| `version` | `int64` | 每次**被接受**的操作 +1（回滚恢复为快照记录值） |
| `changes` | `int64` | 累计实际字段/对象变更数 |
| `last_op` / `last_error` | `string` | 最近操作名 / 错误文本 |

Sprite 几何为**整数像素网格**，`color` 为打包 RGB（`image.PackRgb`）。渲染与 `image.FrameHash` 全程整数；没有浮点、没有墙钟、没有随机源。热操作是事件驱动的 O(注册表 + 实例)，不在每帧调用；渲染复用调用方传入的 `image.Image`，每次返回一份 `RenderStats`。

### 9.2 API

```wang
StoreNew() -> HotReloadStore
PrefabNew(name) -> Prefab
PrefabAddSolid(p, local_id, name, x, y, w, h, color)
PrefabAddTextured(p, local_id, name, x, y, asset)

PutAsset(store, name, img) -> ChangeResult        // 资产表登记/替换
RegisterPrefab(store, def) -> ChangeResult        // 启动后新增 prefab + 生成一个实例
ApplyOverride(store, inst_index, local_id, field, vx, vy, vc) -> ChangeResult
SwapTexture(store, name, img) -> ChangeResult     // 资产表换图
Snapshot(store, label) -> ChangeResult
Rollback(store) -> RollbackResult
Render(store, img) -> RenderStats
RunScenario(verbose) -> ScenarioReport
```

`ChangeResult { ok, count, version, error }`；`RollbackResult { ok, restored_version, restored_label, count, error }`。

- `RegisterPrefab` 复制模板进注册表，再复制一份到新实例；重名返回 `ok=false` + `error="prefab already registered: <name>"`，不覆盖。
- `ApplyOverride` 只改**实例**里的 sprite，`field ∈ {position, size, color, visible}`；模板定义永不写入。目标实例/local_id/字段非法时 `ok=false` 且 `version` 不变。重复同值返回 `ok=true, count=0`（幂等）。
- `SwapTexture` 只重指向已有资产名；名字不存在时 `ok=false` + `error="asset not found: <name>"`，不隐式创建。
- `Snapshot` 深拷贝 prefab / 实例 / 图片（含 `rgb` 与 `depth`），记录当前 `version`。
- `Rollback` 弹出最近快照，**完整替换** prefab / 实例 / 资产表，把 `version` 恢复为快照记录值；空栈返回 `ok=false` + `error="no snapshot to roll back to"`，状态不变。没有静默失败。

### 9.3 离屏五阶段对照

`RunScenario` 在 24×12 离屏帧上跑完整闭环，另用第二张帧缓冲把每个阶段再渲染一次比对 hash：

1. base：一个 solid prefab（7×5）+ 一个 textured prefab（6×4）。
2. `RegisterPrefab(st, extra)` 新增 6×5 sprite → 像素数增加。
3. `ApplyOverride(st, 0, 1, "position", 2, 2, 0)` 移动实例 sprite → 覆盖区域签名变化。
4. `SwapTexture(st, "tex", blue)` → 帧颜色/hash 变化（同区域由红变蓝）。
5. `Rollback` → `image.FrameHash` 与 base **逐位相同**。

历史用例 `RenderReportsPositiveOpCountWithNoWallClock` 的输出如下。

```
[hot-reload] stage=base     pixels=59 ops=59 cover=4400 hash=3546452412691752
[hot-reload] stage=added    pixels=89 ops=89 cover=7145 hash=-981573574758866
[hot-reload] stage=override pixels=89 ops=89 cover=8020 hash=-7770946342585624
[hot-reload] stage=swap     pixels=89 ops=89 cover=8020 hash=7487890745079686
[hot-reload] stage=rollback pixels=59 ops=59 cover=4400 hash=3546452412691752
[hot-reload] version base=2 reg=3 ovr=4 swap=5 restored=2 deterministic=true
```

`cover` = 覆盖像素线性下标之和（面积签名），`ops` = 整数像素访问计数。新增后像素 59→89；override 后 `cover` 4400→8020（阶段 2 为 7145）；swap 后 `hash` 改变；rollback 后 `hash=3546452412691752` 与 base 相同。`DoubleRunHashesIdentical` 独立跑两遍场景，五个阶段的 hash 全部相等。

### 9.4 性能口径

- 断言只用整数计数（`pixels`、`ops`、`cover`、`hash`、版本号），**不用墙钟**；打印的耗时来自测试 harness，仅供观察。
- 解释器单测实测（本机 debug，1 线程）：完整场景约 2.1–2.3 s/次，双跑用例约 4.3 s；耗时主要来自 `image.FrameHash` 对 24×12 RGB 缓冲的 FNV-1a（`png.Xor32`，每字节 32 步整数运算），不是热操作本身。
- native（`-j 1 --native`）：13/13 通过，0 unsupported。
- 新增、覆盖、换图、快照与回滚按事件执行。`Render` 复用帧缓冲，要清屏、遍历实例和精灵，还需查找纹理。`ops` 只统计绘制的像素访问。

### 9.5 复验入口

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
$case = @('test','tests/HotReload.test.wang','--strict','-j','1')
Invoke-BeProcess $w $case 90 -SlotWaitSeconds 30
Invoke-BeProcess $w ($case+'--native') 90 -SlotWaitSeconds 30
```

历史 VM 和 native 各通过 13 个用例，覆盖新增、覆盖、替换、回滚、幂等、重复名称、未知资产和空栈诊断。该测试直接持有 `image.Image`，没有验证磁盘资源句柄、文件监听、YAML、PNG 交付或 Release 长跑。

## 10. 旧容器迁移记录

历史 `WANGLIB\x01`、`WANGLIB\x02` 和 `wanglib/2` 夹具只供迁移回归。旧容器使用的 `Lib2Image`、`InstallBytes`、`HotInstall` 和代际方法表不构成当前 `WANGWBC1` 的 Player 安装入口。

2026-12-20 的 Linux x64 debug 记录中，`tests/WanglibRuntime.test.wang` 在 VM 和 native 各通过 9 项，`tests/WanglibE2e.test.wang` 各通过 3 项。覆盖旧容器的代数递增、布局不匹配、旧代数保留、HandleTable 和篡改拒绝。旧样本的调用返回值从 42 变为 43。当前入口和对应证据见 [Player 模块清单](player-modules.md)。
