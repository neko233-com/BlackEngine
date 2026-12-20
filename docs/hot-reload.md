# Hot reload (editor dev path)

BlackEngine 编辑器开发期热重载车道说明。规则与语言侧机制对齐 wang 仓 `docs/hot-reload.md`，本文件只讲引擎侧落地。

## 1. 分叉：dev 能力 ≠ 发行能力

| 路径 | 运行时 | 是否支持热更 |
| --- | --- | --- |
| 编辑器 / 开发期 | VM（解释器）+ `.wanglib` 整包装载 / 卸载 | 支持：改代码保存即换装，进程不重启 |
| 发布产物 | Cranelift native | **不支持**：原生二进制无法原地换代码，性能优先 |

不要给 native 产物加热更逻辑。native 路径的 `HotReload.wang` 只提供状态契约与校验，不调用任何装载/卸载入口。

## 2. 职责边界（已核对语言侧内置表）

Wang 脚本层**没有**进程 spawn 内置，也**没有**运行时装载 `.wanglib` 的内置入口（已对 `builtins.rs` 内置注册表逐项核对：仅 `os.exit`，无 `exec`/`spawn`/`load_lib`）。因此：

- **宿主 / CLI watcher 拥有**：监视文件变化 → 重新编译出 `.wanglib` → `Vm::load(preserve_hot=true)` → 安全点换装。对应命令：`wang run -w`、`wang run app.wanglib --watch`。
- **引擎 `src/editor/HotReload.wang` 拥有**：
  - 换装前状态快照（保留三元组）；
  - 换装后逐位校验，决定 accept / reject；
  - 字段 schema 兼容分类与回滚记录；
  - mtime 轮询钩子（`io.watch_poll`，间隔来自配置项，不硬编码睡眠）。

引擎侧不直接触发编译或装载；它是宿主换装流程的状态校验与策略层。

## 3. 保留状态三元组

`HotSnapshot` 在换装前后必须逐位相同：

| 字段 | 类型 | 含义 |
| --- | --- | --- |
| `px`, `py`, `pz` | `float64` | 选中对象坐标（三个浮点都比） |
| `score` | `int64` | 分数 |
| `entity_count` | `int64` | 实体计数 |

`hot_state_eq` 对三项逐位比较，任一不等即判漂移。`hot_verify`：一致则 `reload_count++`、状态 `ok`；不一致则 `reject_count++`、状态 `rejected`，**保留旧快照与旧版本号**，由宿主继续服务旧模块。

## 4. 迁移语义（与语言侧一致）

换装时按字段名递归迁移：

- **同名同类型**：保留旧值。
- **新增字段**：取类型零值或 `@default(...)`；引擎分类为 `compatible-add-field`。
- **删除字段**：语言侧打印 `[wang] hot-swap: dropped field <name>`；引擎分类为 `compatible-drop-field`。
- **同名不同类型**：不兼容，整包拒绝，回滚保留旧模块。
- **改名（删一个加一个）**：保守判为 `incompatible-rename`，拒绝装载。

`schema_diff(old, nw)` 输出可读原因列表；`classify(old, nw)` 返回 `compatible-body` / `compatible-add-field` / `compatible-drop-field` / `incompatible-type` / `incompatible-rename`；`schema_compatible` 为前三种之一时允许换装。

## 5. 回滚要求

类型不兼容的热更必须：

1. 拒绝装载，不把新模块接入调用路径；
2. 保留旧模块继续服务（旧逻辑仍能跑出正确值）；
3. 进程不崩、不静默丢状态；
4. 给出明确错误文本（语言侧格式：`[wang] hot-swap rejected: <path>: expected <ty>, found <ty>; old module kept serving`）。

引擎侧 `hot_reject(state, reason)` 记录拒绝原因、累加拒绝计数、保留旧版本与旧快照。

## 6. 配置

`HotConfig`：

- `poll_ms: int64` — 轮询间隔（配置项，运行器默认 200 ms）；
- `enabled: bool`；
- `watch_path: string` — 监视的源文件 / `.wanglib`；
- `max_rejects: int64` — 连续拒绝上限（默认 3，供宿主熔断判断）。

轮询钩子 `hot_poll(state, prev_json)` 包装 `io.watch_poll`，返回 `{changed, current}`；上一次快照由调用方持有传入。

## 7. 实测记录（本机 debug 构建）

### 引擎契约（解释器单测，可复跑）

```powershell
$w = "...\wang\target\debug\wang.exe"
& $w test . -j 4
# result: 94 passed, 0 skipped, 0 failed, 94 total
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

分两层测量：Wang 脚本层没有运行时装库内置，引擎契约层在单进程内基准；端到端真实换装由宿主 CLI watcher 在同一前台子进程内驱动 50 轮。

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
- 分配代理（累计快照对象数）：r10 10000 / r20 20000 / r30 30000 / r40 40000 / r50 50000；`gc.collect()` 回收 0 —— 局部对象走引用计数即时释放，无循环残留。

**复测过程记录**：首轮 harness 用 temp 文件 + `Move-Item` 换装，文件在改名瞬间缺失，watcher 轮询读到 `cannot open ... os error 2`，4 轮漏触发（46/50）；改直写原文件后达到 50/50。漏触发是 **harness 文件写竞态**，不是装载器缺陷：旧模块持续服务、无拒绝、无崩溃。

## 8. 未做 / 受限项

- **[范围边界·替代已给] 编辑器内重装按钮**：重装走现有 CLI watcher 与宿主 `WanglibRuntime.HotInstall` 入口；GUI 按钮属编辑器 UI 车道，非 wanglib/2 未落地项。
- **[范围边界·替代已给] 连续拒绝熔断**：`max_rejects` 已记录；宿主可在 `InstallBytes` 返回 reject 时按计数停用候选源（策略在宿主，切片不擅自替宿主拒绝）。
- **[不可行·语言边界与替代] 嵌套 struct 字段零值 / `@hot_migrate` 版本钩子**：依赖语言侧迁移语义，Wang 切片不能凭空生成；替代是宿主按布局哈希拒绝不兼容升级并重装模块（现有默认行为），旧模块继续服务。
- **[blocked] native 热更**：Cranelift 原生产物不支持，符合分叉约定。
- 批量 50 次 RSS / P50/P99 已实测（见上节）；样本为 debug 构建、本机单进程，release 与多轮长跑未测。
---

## 9. 运行时热更车道（`src/runtime/HotReload.wang`）

编辑器 dev-path（第 1–8 节）换的是**代码包**；本节换的是**运行中的游戏数据**：启动后新增 prefab、修改实例字段/变换、替换图片资源。两者互不依赖，可同时存在。

### 9.1 状态模型与硬约束

`HotReloadStore` 不是全局单例，而是每次调用显式传入的参数对象。仓库内**没有顶层 `var`**，也没有持有可变对象的顶层 `let`——native AOT 不跨调用保留可变全局，因此所有状态随参数流入流出。

| 字段 | 类型 | 含义 |
| --- | --- | --- |
| `prefabs` | `List<Prefab>` | 名字 -> prefab 定义（模板：`sprites` 列表） |
| `instances` | `List<Instance>` | 活实例列表；每实例持有模板 sprite 的副本 |
| `assets` | `List<AssetEntry>` | 名字 -> `image.Image` |
| `snapshots` | `List<StoreSnapshot>` | 版本化快照栈（LIFO） |
| `version` | `int64` | 每次**被接受**的操作 +1（回滚恢复为快照记录值） |
| `changes` | `int64` | 累计实际字段/对象变更数 |
| `last_op` / `last_error` | `string` | 最近操作名 / 错误文本 |

Sprite 几何为**整数像素网格**，`color` 为打包 RGB（`image.pack_rgb`）。渲染与 `frame_hash` 全程整数；没有浮点、没有墙钟、没有随机源。热操作是事件驱动的 O(注册表 + 实例)，不在每帧调用；渲染复用调用方传入的 `image.Image`，帧内不分配。

### 9.2 API（纯新增，未改任何冻结签名）

```wang
store_new() -> HotReloadStore
prefab_new(name) -> Prefab
prefab_add_solid(p, local_id, name, x, y, w, h, color)
prefab_add_textured(p, local_id, name, x, y, asset)

put_asset(store, name, img) -> ChangeResult        // 资产表登记/替换
register_prefab(store, def) -> ChangeResult        // 启动后新增 prefab + 生成一个实例
apply_override(store, inst_index, local_id, field, vx, vy, vc) -> ChangeResult
swap_texture(store, name, img) -> ChangeResult     // 资产表换图
snapshot(store, label) -> ChangeResult
rollback(store) -> RollbackResult
render(store, img) -> RenderStats
run_scenario(verbose) -> ScenarioReport
```

`ChangeResult { ok, count, version, error }`；`RollbackResult { ok, restored_version, restored_label, count, error }`。

- `register_prefab` 复制模板进注册表，再复制一份到新实例；重名返回 `ok=false` + `error="prefab already registered: <name>"`，不覆盖。
- `apply_override` 只改**实例**里的 sprite，`field ∈ {position, size, color, visible}`；模板定义永不写入。目标实例/local_id/字段非法时 `ok=false` 且 `version` 不变。重复同值返回 `ok=true, count=0`（幂等）。
- `swap_texture` 只重指向已有资产名；名字不存在时 `ok=false` + `error="asset not found: <name>"`，不隐式创建。
- `snapshot` 深拷贝 prefab / 实例 / 图片（含 `rgb` 与 `depth`），记录当前 `version`。
- `rollback` 弹出最近快照，**完整替换** prefab / 实例 / 资产表，把 `version` 恢复为快照记录值；空栈返回 `ok=false` + `error="no snapshot to roll back to"`，状态不变。没有静默失败。

### 9.3 重渲染证明（base / new / rollback 三帧）

`run_scenario` 在 24×12 离屏帧上跑完整闭环，另用第二张帧缓冲把每个阶段再渲染一次比对 hash：

1. base：一个 solid prefab（7×5）+ 一个 textured prefab（6×4）。
2. `register_prefab("extra")` 新增 6×5 sprite → 像素数增加。
3. `apply_override(...,"position",2,2,...)` 移动实例 sprite → 覆盖区域签名变化。
4. `swap_texture("tex", blue)` → 帧颜色/hash 变化（同区域由红变蓝）。
5. `rollback` → `frame_hash` 与 base **逐位相同**。

实测证据（`-v` 捕获，`wang test ... -j 1 -v render_reports_positive_op_count_with_no_wall_clock`）：

```
[hot-reload] stage=base     pixels=59 ops=59 cover=4400 hash=3546452412691752
[hot-reload] stage=added    pixels=89 ops=89 cover=7145 hash=-981573574758866
[hot-reload] stage=override pixels=89 ops=89 cover=8020 hash=-7770946342585624
[hot-reload] stage=swap     pixels=89 ops=89 cover=8020 hash=7487890745079686
[hot-reload] stage=rollback pixels=59 ops=59 cover=4400 hash=3546452412691752
[hot-reload] version base=2 reg=3 ovr=4 swap=5 restored=2 deterministic=true
```

`cover` = 覆盖像素线性下标之和（面积签名），`ops` = 整数像素访问计数。新增后像素 59→89；override 后 `cover` 4400→8020（阶段 2 为 7145）；swap 后 `hash` 改变；rollback 后 `hash=3546452412691752` 与 base 相同。`double_run_hashes_identical` 独立跑两遍场景，五个阶段的 hash 全部相等。

### 9.4 性能口径

- 断言只用整数计数（`pixels`、`ops`、`cover`、`hash`、版本号），**不用墙钟**；打印的耗时来自测试 harness，仅供观察。
- 解释器单测实测（本机 debug，1 线程）：完整场景约 2.1–2.3 s/次，双跑用例约 4.3 s；耗时主要来自 `image.frame_hash` 对 24×12 RGB 缓冲的 FNV-1a（`png.xor32`，每字节 32 步整数运算），不是热操作本身。
- native（`-j 1 --native`）：13/13 通过，0 unsupported。
- 热操作复杂度：`register_prefab` O(模板 sprite 数)，`apply_override` O(实例 sprite 数)，`swap_texture` O(资产数)，`snapshot`/`rollback` O(全部对象 + 图片字节)；均为事件驱动，不进入帧循环。`render` 为 O(可见 sprite 覆盖像素)，复用帧缓冲、零分配。

### 9.5 验证记录

```powershell
$w = "C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
$be = "C:\Users\14170\Desktop\Code\neko233-Projects\BlackEngine"

& $w check "$be\src\runtime\HotReload.wang"
# ok: 3 module(s), 54 function(s), 12 struct(s)

& $w test "$be\tests\HotReload.test.wang" -j 1
# result: 13 passed, 0 skipped, 0 failed, 13 total

& $w test "$be\tests\HotReload.test.wang" -j 1 --native
# native: 13 passed, 0 failed, 0 unsupported, 1 file(s)
```

13 个用例覆盖：增 prefab 增像素、override 改覆盖区、换图改色、rollback 还原 base hash、双跑 hash 一致、定义不被 override 改写、幂等 override、重名拒绝、非法 override 目标拒绝、未知资产拒绝、空栈 rollback 拒绝、快照 LIFO + 版本、ops/pixels 正数证据。

### 9.6 边界与未做

- **[范围边界·替代已给] PNG 落盘**：本车道以离屏 `image.Image` + `frame_hash` 验证；需要肉眼图由调用方调 `core/ImageIo.wang` 导出，不在热更运行时职责。
- **[范围边界·替代已给] YAML 双向绑定**：热更车道消费内存 `Prefab`/`image.Image`；文件监听与序列化由编辑器 `SceneIoYaml` 负责，不混入热更切片。
- **[范围边界] 接口锁登记**：纯新增模块未改动冻结签名；接口锁由整合者在冻结 API 时补记。
- **[blocked] 与 `src/scene/Prefab.wang` 的 AssetManager 句柄打通**：现有 prefab 模块走 refcount 句柄 + 磁盘读取；本车道资产表直接持有 `image.Image`。两者尚未桥接（本车道不修改既有模块）。
- **[未验证] release AOT 构建产物**：当前只验证 debug 解释器与 `--native` 测试通道，未打 release 包实测长跑。

## 10. wanglib/2 运行时边界（`src/runtime/WanglibRuntime.wang`）

代码热更车道的引擎侧闭环（语言侧 `packages/wanglib` 切片）：接收解码后的 `Lib2Image` 候选 → 按 ABI / 代数 / 布局历史判定兼容 → 只把导出白名单内、带 `HOT_UPDATABLE` 标记的方法绑进新代数 MethodTable，旧代数保留给旧帧；跨边界引用走每代数独立的 HandleTable。

最终版热更方案（AGENTS §0.1）：引擎/运行时走 Cranelift AOT 原生，玩法走 `wanglib/2` 由内嵌切片 WangVM 解释执行；Hybrid AOT/WangLib 是唯一正式热更路径，原生优先。不存在「第二代/二代热更」。纯 Wang 切片已落地 WBC 0..52（含 F64、对象/字段、局部/原生调用、位运算窄化、Throw）、对象堆+HandleTable GC（含显式字段 kind 与按帧 `FrameExit` / 按代际 `RetireGeneration` 回收 API）、WHM1/WYA1/WSM1 自动入口解析/绑定/分派与热更生命周期接线；`.whm` 与 gameplay `.wanglib` 已在 CLI/Player 真实入口自动装载，DirectNative/ToNative 由 `src/runtime/WanglibHost.wang` 的 `HostNativeEntry`/`NativeCallout` 宿主回调接线（纯 Wang 无 FFI，无法直接跳到 raw native PC；外部宿主实现 `NativeCallout` 即可，详见 `docs/wanglib.md` §5，无未落地项）。

边界规则（AGENTS §0.1）：

- 热更只覆盖镜像 `exports` 的 WangLib 公共 API；未导出或未标记热更的方法不绑入新代数。
- 代数必须严格递增；回退代数直接拒绝，旧模块继续服务。
- 旧类型的 id / 名字 / `layout_hash` 必须一致；字段名 / 偏移 / 大小 / 类型变化导致布局哈希不一致时拒绝迁移，不静默冷启。

验证记录（Linux x64 VM，wang debug CLI，2026-12-20）：`tests/WanglibRuntime.test.wang` 9 用例，VM 与 `--native` 通道均 9/9 通过——首装落代数 1、兼容新代数 rebind、代数回退拒绝并保留旧代数、布局哈希不一致拒绝并保留旧代数、HandleTable 存取回环、`InstallBytes` 按魔数分流并拒绝 wanglib/1 与未知流、`HotInstall` 记录 accept/reject 与 active version（`WanglibHotState`）。`tests/WanglibE2e.test.wang` 3 用例在 VM 与 `--native` 通道均通过：真实 `wang build-lib --format 2` 产物经 `InstallBytes` 解码/校验/解释执行返回期望值（`twice(21)=42`），第二代数 rebind 后返回 `43`，旧代数槽位仍解析到 gen1 实现；整包摘要篡改被拒绝。

`tools/verify-hot-update.ps1` 的 runtime 阶段同时跑 `HotReload`（13）/ `EditorHotReload`（10）/ `WanglibRuntime`（9）三套 `.test.wang`（`--native`）；`tools/be.ps1 hot` 与 CI `hot` 阶段（`BE_HOT_FULL=1` 全量 7/7）已接入同一脚本。全部 11 个 `Wanglib*.test.wang` VM/native 均 92 passed / 0 failed（含显式 `FrameExit`/`RetireGeneration`、typed field ref 追踪、宿主 `.whm` 自动装载与 NativeCallout 接线；`AgentCli` 12/12 含 `wanglib probe`）。`tools/player.ps1` 打包时经 `tools/build-wanglib.ps1` 把 staged gameplay 归档为 `<applicationId>-gameplay.wanglib` 并复制稳定 `gameplay.wanglib` sidecar（唯一支持 wanglib/2：wrapper 依赖上游默认 format 2 并校验 help 默认值为 2，无显式 `--format` hack；`BE_WANGLIB_FORMAT` 仅接受 `2`；Player 启动自动装载）。`InstallBytes`/`HotInstall` 仅接受 `WANGLIB\x02`，显式拒绝 wanglib/1 与未知流。
