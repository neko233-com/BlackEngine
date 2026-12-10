# BlackEngine

A game engine written in Wang. Not a Unity fork, not a Unity compatibility layer: no scene-graph legacy, no `GameObject`/`MonoBehaviour` baggage, no C# scripting runtime. Target parity is **Unity 7 URP in capability**, not in API shape.

- Language: 100% Wang (`*.wang`), zero C++/C#/Rust in the engine itself.
- Memory: built for Wang's no-GC ownership mode — deterministic, frame-bounded allocation, no tracing collector in the hot path.
- Platforms: Windows / Linux / macOS desktop, Android, iOS — all through Wang's own cross-compilation targets (`wang build-bin --target <name>`).
- Hot reload: native to the language, not bolted on. Wang's `.wanglib` + hot-swap state migration is the engine's mod/hotfix path (the HybridCLR role, without IL2CPP).
- Windowing/GPU: host bindings via Wang `extern`/DLL import (Win32 first), never baked into the language core.

## Status

`0.1.0` — kernel only. What exists today is real, runnable code:

| Area | State |
|---|---|
| Fixed-timestep scheduler, frame stats | implemented (`src/main.wang`) |
| Vec3 / Transform / Entity / Camera data model | implemented |
| Visibility pass + draw list builder | implemented (layer mask, near/far clip) |
| Math: add/scale/dot | implemented |
| Renderer backends (D3D12 / Vulkan / Metal) | planned |
| Asset pipeline, scene serialization | planned |
| Hot-reload plugin host | planned (language support already exists) |

Run it:

```powershell
wang run src\main.wang
wang test .
```

## Design constraints

1. **No hidden allocations per frame.** Frame data lives in pre-sized containers; the engine never relies on a collector to clean up.
2. **Determinism first.** Simulation is a pure function of `(state, dt)`; replay and lockstep netcode stay possible.
3. **URP-shaped rendering.** One render pipeline object, explicit render passes, per-camera cull masks, no built-in pipeline to keep alive for compatibility.
4. **Host boundary is thin and explicit.** OS calls (window, input, file, GPU) go through `extern` DLL imports; the kernel stays portable.
5. **Hot reload is a language feature.** Engine modules are `.wanglib` archives; state migrates by field name on swap.

## Layout

```
src/main.wang      kernel: scheduler, scene data, visibility, demo entry
tests/*.test.wang  language-level tests (run with `wang test .`)
docs/architecture.md  module map and roadmap
```

## Relation to Wang

BlackEngine is an independent Git repository, consumed as a normal Wang package (git tag dependency), never as a submodule of the Wang compiler repo. Requires Wang 0.1.x with native AOT (`wang build-bin --backend native`).
