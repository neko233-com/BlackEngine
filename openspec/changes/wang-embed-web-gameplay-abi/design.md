## Decisions

`wang build --target wasm` emits a fixed interpreter runtime with no arbitrary user WASM exports. Rather than emulating Emscripten's `_BEGame*` C ABI, the host wraps that runtime: gameplay input `(ticks, buttons)` is encoded into the `env.wang_host_now_ms` import read by `Time.NowMs()`, and the game prints `BE-GAME/1 <68 floats>` captured via `env.wang_host_print`. Simulation remains deterministic and free of wall-clock reads.

The compiled Wang bundle JSON is appended to `gameplay.wasm` after a `BEWANG-BUNDLE/1` marker (trailing bytes after a WASM module are ignored by `WebAssembly.instantiate`), so `web/game.mjs` needs no signature change to its `createGame(wasmBinary)` call.

## Risks / Trade-offs

Each frame interprets the bundled Wang source once (no JIT), matching the AGENTS.md WBC/runtime direction. Existing project templates written for the retired C++ emitter must adopt `GameProtocol.wang` to emit `BE-GAME/1`. Snapshot/restore currently captures a deterministic 24-byte cursor; full project state migration across versions remains a follow-up.
