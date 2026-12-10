# Hot reload (editor dev path)

BlackEngine 编辑器开发期热重载车道说明。规则与语言侧机制对齐 wang 仓 `docs/hot-reload.md`，本文件只讲引擎侧落地。

## 1. 分叉：dev 能力 ≠ 发行能力

| 路径 | 运行时 | 是否支持热更 |
| --- | --- | --- |
| 编辑器 / 开发期 | VM（解释器）+ `.wanglib` 整包装载 / 卸载 | 支持：改代码保存即换装，进程不重启 |
| 发布产物 | Cranelift native | **不支持**：原生二进制无法原地换代码，性能优先 |

不要给 native 产物加热更逻辑。native 路径的 `hot_reload.wang` 只提供状态契约与校验，不调用任何装载/卸载入口。

## 2. 职责边界（已核对语言侧内置表）

Wang 脚本层**没有**进程 spawn 内置，也**没有**运行时装载 `.wanglib` 的内置入口（已对 `builtins.rs` 内置注册表逐项核对：仅 `os.exit`，无 `exec`/`spawn`/`load_lib`）。因此：

- **宿主 / CLI watcher 拥有**：监视文件变化 → 重新编译出 `.wanglib` → `Vm::load(preserve_hot=true)` → 安全点换装。对应命令：`wang run -w`、`wang run app.wanglib --watch`。
- **引擎 `src/editor/hot_reload.wang` 拥有**：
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

其中热更契约用例 10 个（`tests/editor_hot_reload.test.wang`）：快照等值 / 任一字段漂移 / accept 计数 / reject 保留旧快照 / 增删字段原因 / 类型不兼容 / 改名不兼容 / 拒绝原因累积保留版本。

无头运行器（VM）输出：

```
== editor hot-reload dev harness ==
config: poll_ms=200 watch=build/scene.wang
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

**B. 引擎契约层（单进程内基准 `src/editor/bench_hotreload.wang`）**

- 50 轮 × 每轮 500 次「快照 → classify → diff → 逐位 verify/accept」；accept=25000，reject=0。
- 每轮（500 次内层）块耗时：P50 242 ms，P99 341 ms，min 191 ms，max 342 ms（这是内层批量块耗时，不是单次换装成本；单次换装成本见 A 层）。
- 分配代理（累计快照对象数）：r10 10000 / r20 20000 / r30 30000 / r40 40000 / r50 50000；`gc.collect()` 回收 0 —— 局部对象走引用计数即时释放，无循环残留。

**复测过程记录**：首轮 harness 用 temp 文件 + `Move-Item` 换装，文件在改名瞬间缺失，watcher 轮询读到 `cannot open ... os error 2`，4 轮漏触发（46/50）；改直写原文件后达到 50/50。漏触发是 **harness 文件写竞态**，不是装载器缺陷：旧模块持续服务、无拒绝、无崩溃。

## 8. 未做 / 受限项

- **[planned] 编辑器内可触发重装**：当前编译→装载由 CLI watcher 完成，编辑器 UI 未接"重新加载当前脚本"按钮。
- **[planned] 连续拒绝熔断**：`max_rejects` 已记录，宿主侧熔断动作未接。
- **[planned] 嵌套 struct 字段零值 / `@hot_migrate` 版本钩子**：依赖语言侧，引擎未单独实现。
- **[blocked] native 热更**：Cranelift 原生产物不支持，符合分叉约定。
- 批量 50 次 RSS / P50/P99 已实测（见上节）；样本为 debug 构建、本机单进程，release 与多轮长跑未测。
