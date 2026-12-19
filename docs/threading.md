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
