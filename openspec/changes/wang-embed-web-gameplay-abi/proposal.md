## Why

The retired Wang C++ emitter backend blocked `-Game` Web packages. The current Wang Release provides a wasm bundle runtime (`wang_alloc`/`wang_free`/`wang_run_bundle`), so the Web gameplay host can migrate without emulating Emscripten exports.

## What Changes

- Add `src/game/GameProtocol.wang` defining `BE-GAME/1`: `(ticks, buttons)` enter through the wasm runtime host clock, and the pure-Wang game emits 68 deterministic project pose floats.
- Add `web/examples/GameDemo.wang` as the protocol reference entry.
- Replace `web/compile-game.ps1` retired gate with `Assert-BeWasmHost` and emit `gameplay.wasm = wang_wasm runtime + BEWANG-BUNDLE/1 marker + bundle.json` plus `gameplay.mjs`/`game.mjs` host adapter.
- Add `web/gameplay.mjs` implementing the existing `_BEGame*` surface (`Init/Create/Destroy/Frame/Sprites/Speed/Snapshot/Restore`, `_malloc/_free`, `HEAPU8/HEAPF32`) on top of the Wang wasm runtime.
- Add `web/gameplay.test.mjs` and `tools/test-web-game-abi.ps1`.

## Capabilities

### New Capabilities

- `wang-embed-web-gameplay-abi` defines the BE-GAME/1 Web gameplay protocol and adapter.

## Impact

`web/game.mjs` and `tools/pack-web.ps1 -Game` remain compatible. Project templates still need migration from the legacy C++ emitter entry convention to `BE-GAME/1`; `tools/mini-game.ps1` remains on its own retired gate.
