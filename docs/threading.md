# Logical threads and render lanes

BlackEngine follows the classic UE primary-thread split: **Game**, **Render**, **RHI**
(three logical lanes). UE also has worker/task pools and audio/loading threads, so
"three" means the three frame-critical lanes, not the total OS thread count. UE6's
Verse path is transactional/multi-core and does not remove these render-owner
boundaries. Some renderers merge RHI into the render thread (two physical threads).

The engine never branches on physical thread count. Code uses the same protocol:

1. `StartFrame` on Game lane
2. `SubmitRender`: Game -> Render (snapshot/command handoff)
3. `SubmitRhi`: Render -> RHI
4. `EndFrame`: RHI -> Game (next frame)

`src/runtime/Threading.wang` maps the logical lanes to a host topology:

| mode | actual threads | Game | Render | RHI | use |
|---|---|---:|---:|---:|---|
| `solo` | 1 | 0 | 0 | 0 | WebGL/WebGPU/wasm, single-core |
| `paired` | 2 | 0 | 1 | 1 | RHI merged into render |
| `split` | 3 | 0 | 1 | 2 | native desktop with RHI thread |

`ModeAuto()` probes `Thread.AvailableParallelism()` (VM, native AOT and wasm).
Web hosts force `solo`; all lanes then run on the single JS/browser thread while the
engine still executes the same three logical phases. Lane guard violations are
counted (`Rejected`) instead of silently racing. `Queue` is a bounded, batched
frame-boundary mailbox for cross-lane commands; overflow increments `Dropped`.

This layer establishes the logical lane/barrier contract and deterministic single
thread execution. Native hosts can bind each physical lane to an OS thread later
without changing engine gameplay/render code.

## 平台能力与并行预算

`Threading.Create(os, arch, target, logical, memory_bytes)` 生成纯数据 `Profile`；`Threading.Detect()` 从 `Runtime.Platform/Cpu/Memory` 探测。

| 平台 | 逻辑车道 | 物理线程 | 计算 worker | 说明 |
|---|---|---|---|---|
| 桌面（Windows/macOS/Linux） | Game/Render/RHI | split（≥3 核）/ paired（2 核）/ solo（1 核） | `min(192, CPU×2) - 1`，预留 1 个交互线程 | 计算任务按 worker 上限切分 |
| Android / iOS | 同上 | paired（Render+RHI 合并） | `min(6, CPU×2) - 1`，最低 1 | 预留主/UI 线程，控制发热和核心占用 |
| WebGL / WebGPU / wasm | 同上（协议不变） | solo（三车道共享唯一线程） | 1 | `PlanTasks/SplitChunks` 退化为串行单块 |

`PlanTasks(profile, n)` 与 `SplitChunks(profile, total, min_chunk)` 输出 `workers/tasks/serial/chunk`，任何宿主都不能超过其 worker 预算；单线程/Web 宿主始终 `serial=true`、`workers=1`。测试：`tests/Threading.test.wang` VM/native 8/8。
