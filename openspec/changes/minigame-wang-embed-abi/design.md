## Decisions

The mini-game `gameplay.js` is generated as one self-contained CommonJS file (no dynamic require/import/eval) because `minigame/package.mjs` wraps and hashes it. Device hosts instantiate the bundled Wang wasm runtime synchronously; the offline simulated host intentionally disables WebAssembly and receives a deterministic BE-GAME/1 contract stub. Trusted local export tests may pass `--allow-wasm` to `verify-package.mjs` so the real Wang gameplay source executes in the simulator.

Stateful gameplay is preserved without hidden globals by persisting the deterministic `(ticks, buttons)` input tape in the in-memory wasm FS (`be-game.tape`) and replaying it from `project_create()` each call. `Time.NowMs()` carries only the current frame's bounded step tape; no wall clock or random source enters simulation.

`backend_policy.js` selects WeChat iOS `metal → webgpu → webgl2`, WeChat Android `webgpu → webgl2`, and Douyin `webgpu` only; direct Metal rendering goes through `metal.js` only when a native bridge exists.

## Risks / Trade-offs

Tape replay cost grows with session length; checkpointed state snapshots are a follow-up. Real WeChat iOS Metal bridge and Android WebGPU hardware behavior cannot be proven on this macOS host; simulated host and policy tests cover ABI and selection only.
