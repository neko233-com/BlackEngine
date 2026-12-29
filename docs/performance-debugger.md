# Performance Debugger — 纯 Wang 操作计数 Profiler

状态：`[implemented]`（本机双端验证，证据见文末）。
模块：`src/tools/PerfDebugger.wang` · 测试：`tests/PerfDebugger.test.wang`。

要查看 Windows 工程玩家的主线程阶段、进程私有内存、实际提交量及异步 GPU 时间戳，请看[单人 Play 性能流](player-transport.md#单人-play-性能与绘制事件)。下表的能力状态只描述纯 Wang 计数模块，不代表 Windows 玩家宿主。

## 1. 是什么 / 不是什么

Unity Profiler 的**操作计数等价物**，给非程序人员看热点：哪个 scope 吃了多少操作、字节、分配和调用，占多少比例。

**计数模型**（本车道实现）：调用方显式喂 `ops / bytes / allocs / calls` 和 `tick`；引擎只累加、汇总、排序、出文本。
**墙钟时间**：绝不读。只有调用方显式注入 `ReportSetWallMs` 才出现，且文本里标 `injected; display-only`，
不参与模拟、排序或 `frame_hash`。同一份 profiler 注入不同 wall-ms，hash 不变。

模拟禁令遵守情况：无墙钟读取、无随机源、无顶层 `var` 全局、无帧内大分配（帧槽 / 子 scope 槽 / 聚合 scratch / 栈 / 排序序全部预分配复用）。

| 能力 | 状态 | 说明 |
|---|---|---|
| 操作 / 字节 / 分配 / 调用计数，scope 树 | `[implemented]` | 本模块 |
| tick 注入、固定步长序列 | `[implemented]` | `BeginFrame(tick)` / `BeginScope(id, tick)` |
| 帧环形缓冲 + dropped 计数 | `[implemented]` | 容量显式，覆盖最旧帧并计 dropped |
| self / total / max / avg / 整数定点占比 | `[implemented]` | 汇总跨全部保留帧 |
| 稳定排序（ops 降序 + 注册序破平局） | `[implemented]` | 插入排序，无哈希遍历依赖 |
| 确定性文本 + frame_hash + UI 导出 | `[implemented]` | 双跑字节一致，双端 hash 一致 |
| 真 CPU 计时器（`QueryPerformanceCounter` 等） | `[planned]` | 需要宿主 FFI；不属于计数模型 |
| 真 GPU 计时器 / timestamp query | `[planned]` | 无 Wang GPU query 绑定 |
| 采样栈（stack sampling） | `[planned]` | 无稳定栈回溯能力 |
| 硬件计数器（PMU / perf events） | `[blocked]` | 无 Wang FFI，无法读 PMU |

`PerfCapability()` 返回上述边界的机器可读串，测试直接断言这些标签。

## 2. 核心概念

- `PerfSample`：`ScopeId`（根为空串）、`Tick`、`Ops`、`Bytes`、`Allocs`、`Calls`、`ChildCount` + `Children`。
  self 计数存在节点自身；total 通过子树求和得到。
- `PerfProfiler`：显式状态对象。字段含 `Capacity`、`Frames`（环形）、`FrameCount`、`Head`、`Dropped`、
  `RegOrder`（首次注册序）、`Stack`（当前打开 scope，栈底是帧根）、`Scratch` / `Order` / `AggStack`（复用工作区）。
- `PerfAgg`：一个 scope 的汇总行；`SelfOps`、`TotalOps`、`MaxOps`（单实例子树 ops 最大值）、
  `AvgOps`（整数 `TotalOps / Instances`）、`PctBps`（self ops 占比，定点 1/10000）、`RegIndex`。
- `PerfReport`：`Header`、`Canonical`（树 + 表，与注入时钟无关）、`Text`（最终文本）、`FrameHash`、
  `Entries`（`List<PerfAgg>` 快照，直接喂 UI/编辑器预览）。

不变量：
1. `BeginFrame` / `BeginScope`（栈空时）开一帧并把帧根压栈；`EndFrame` 要求只剩帧根，然后弹栈。
2. `BeginScope` 在栈非空时要求 `tick == CurrentTick`，否则显式拒绝（错误码 `PerfErrTickMismatch`）。
3. `Record` 只给**当前最内层** scope 加 self 计数；全部父 scope 的 total 在 `ReportBuild` 时由其 self + 后代累加得出。
4. 环形满时覆盖最旧槽，`Dropped += 1`；`ProfilerFrameAt(p, 0)` 永远是最旧保留帧。
5. 排序键：`SelfOps` 降序，`SelfOps` 相等时 `RegIndex` 升序。与哈希遍历顺序无关。
6. `frame_hash` 只对 `Canonical` 做 FNV 风格折叠（`core/Png.wang` 的算术 XOR），不含注入 wall-ms、不含 hash 行自身。

## 3. 公开 API（全部 PascalCase）

生命周期 / 采集：

```
ProfilerNew(capacity) -> PerfProfiler
BeginFrame(p, tick) -> bool          EndFrame(p) -> bool
BeginScope(p, id, tick) -> bool      EndScope(p) -> bool
Record(p, ops, bytes, allocs, calls) -> bool
Merge(dst, src) -> bool              Reset(p)
```

报告 / 预览 / 查询：

```
ReportBuild(p) -> PerfReport
ReportSetWallMs(r, ms)               ReportExport(r) -> string
ReportText(r) / ReportCanonical(r) / ReportFrameHash(r) / ReportHash(r)
ReportEntryCount(r) / ReportEntryAt(r, i) -> PerfAgg
ReportFrames(r) / ReportDropped(r) / ReportTotalSelfOps(r)
ReportInjectedWallMs(r) / ReportHasInjectedWall(r)
ProfilerOk / ProfilerLastCode / ProfilerLastError / ProfilerCapacity /
ProfilerFrameCount / ProfilerDropped / ProfilerCurrentTick / ProfilerDepth /
ProfilerRegCount / ProfilerRegAt / ProfilerFrameAt / ProfilerFrameTick /
ProfilerFrameSealed
SampleScopeId / SampleTick / SampleOps / SampleBytes / SampleAllocs /
SampleCalls / SampleChildCount / SampleChildAt / SampleTotalOps / SampleTotalBytes
int_text / pct_text / PerfCapability
```

错误码 getter：`PerfOkCode`、`PerfErrCapacityCode`、`PerfErrTickCode`、`PerfErrTickMismatchCode`、
`PerfErrScopeCode`、`PerfErrFrameCode`、`PerfErrStackCode`、`PerfErrCounterCode`、`PerfErrStateCode`。
失败时 `ProfilerLastCode` / `ProfilerLastError` 给出显式原因，不静默降级。

## 4. 报告样例（来自测试真实输出）

```
perf-report v1 frames=2 dropped=0 tick_first=0 tick_last=1 scopes=4 total_self_ops=21
wall-ms=none (no injection; simulation unaffected)
tree last-frame tick=1:
   self_ops=0 total_ops=9 bytes=0 allocs=0 calls=0 tick=1
    A self_ops=4 total_ops=9 bytes=8 allocs=1 calls=1 tick=1
      D self_ops=5 total_ops=5 bytes=30 allocs=3 calls=3 tick=1
summary sort=self_ops_desc,reg_asc:
  rank scope self_ops total_ops bytes allocs calls count max_ops avg_ops pct
  1 A self_ops=9 total_ops=14 bytes=18 allocs=2 calls=2 count=2 max_ops=9 avg_ops=7 pct=42.85%
  2 C self_ops=5 total_ops=5 bytes=20 allocs=2 calls=2 count=1 max_ops=5 avg_ops=5 pct=23.80%
  3 D self_ops=5 total_ops=5 bytes=30 allocs=3 calls=3 count=1 max_ops=5 avg_ops=5 pct=23.80%
  4 B self_ops=2 total_ops=2 bytes=4 allocs=1 calls=1 count=1 max_ops=2 avg_ops=2 pct=9.52%
frame_hash=5663604525547511
```

树按录制顺序展示最近一帧；汇总表跨全部保留帧，按上述稳定排序。UI / 编辑器可直接：
`const r = ReportBuild(p); const text = ReportExport(r); const rows = r.Entries;`
`rows` 已按展示顺序排好，字段可直接绑定表格；编辑器无运行预览也能出这份文本 + hash。

## 5. 验证证据（本机，2026-12-11）

命令（PowerShell，工作目录仓库根；只跑本车道单文件，未跑全量）：

```powershell
. ./tools/wang.ps1
$w = Get-Wang
& $w check src/tools/PerfDebugger.wang
& $w test tests/PerfDebugger.test.wang -v
& $w test tests/PerfDebugger.test.wang -v --native
```

结果：

- `check`：`ok: 2 module(s), 96 function(s), 5 struct(s)`。
- 解释器：`8 passed, 0 skipped, 0 failed, 8 total`。
- native AOT：`native: 8 passed, 0 failed, 0 unsupported, 1 file(s)`。
- 数字证据：
  - 嵌套：`self_ops=10 total_ops=17 total_bytes=60 children=2`。
  - 环形：`capacity=2 retained=2 dropped=1 ticks=1,2 ops=2,3`。
  - 排序：`A=9 C=5 D=5 B=2 pct_bps=4285,2380,2380,952 max=9 avg=7`。
  - merge：`frames=3 dropped=0 scopes=A,B`，紧容量 `dropped=3`。
  - 注入：`injected=12` 时 `hash=-4954038116483493` 与未注入一致，`simulation_frames=2`。
  - 双跑：`sha256=37c103645c6e73283cad461eb400f37a0be29765c4583ef1dc241528d5147222`，解释器与 native 的 `frame_hash` 同为 `-4954038116483493`。
  - 越界：`capacity / tick / scope / frame / stack / counter / state` 七个错误码全部命中。

## 6. 使用约束

- tick 由调用方在帧边界注入；同一帧内所有 scope 用同一 tick。嵌套 tick 不一致会被拒绝。
- counter 必须 >= 0，容量必须 >= 1；`ProfilerNew(0)` 返回 `Ok=false` 而非静默退化。
- `Merge` 把来源帧按最旧→最新追加到目标环，注册序合并去重；目标满则照常计 dropped。
- 百分比是整数定点 1/10000（如 42.85% = 4285 bps），不做浮点；文本里的 `pct=xx.yy%` 只是该定点的展示。
- 注入 wall-ms 是**报告装饰**：不要把它当性能结论，也不要写进任何模拟判定；本模型没有真实时间分辨率。

## 7. 帧级火焰图（`FlameFolded` / `FlameGraph`）

- `FlameFolded(p, which)`：把最近保留帧的样本树输出为标准 folded-stack 文本（`Frame;Physics 10` 每行一条，`which` 0/1/2/3 = ops/bytes/allocs/calls，仅输出 self > 0 的节点）；无帧时返回空串。确定性、无随机/墙钟，可被外部火焰图工具消费。
- `FlameGraph(p, width, maxRows)`：最近一帧的有界 ASCII 火焰条（`width` 夹到 1–80、`maxRows >= 1`），每行 `缩进 + scope self= total= |####|`；根为合成 `(frame)`，超过 `maxRows` 截断。无帧返回 `flame v1 frames=0 metric=ops\n`。
- 这是**计数火焰图**，不是采样/CPU 计时栈；`PerfCapability` 的 `cpu-timer/gpu-timer/sampling-stack=[planned]` 仍保持诚实。
- 测试：`tests/PerfDebugger.test.wang` **9/9**（解释器 + native），新增 `FlameGraphFoldedAndAsciiAreDeterministicAndBounded` 覆盖 folded 各 metric、ASCII 行/宽度/行数上限、空帧与双跑逐字节一致。
