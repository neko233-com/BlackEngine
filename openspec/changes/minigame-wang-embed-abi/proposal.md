## Why

`tools/mini-game.ps1` was blocked by the retired C++ emitter gate, and the multi-backend policy for WeChat iOS Metal / Android WebGPU / Douyin was not wired into the runtime.

## What Changes

- Migrate `web/compile-game.ps1 -MiniGame` to the current Wang Release wasm bundle with a generated `WangWasmEntry.wang` importing the staged project gameplay API and emitting `BE-GAME/1` + `BE-SPRITES/1` via `src/game/GameProtocol.wang`.
- Generate a single-file CommonJS `gameplay.js` in `minigame/package-gameplay.mjs` with synchronous `WebAssembly.Module`/`Instance` on device and a deterministic host-ABI fallback when WebAssembly is disabled; persist the input tape in the in-memory wasm FS for exact `(state, dt)` replay.
- Replace `Assert-BeEmbedHostRequired "Mini-game"` with `Assert-BeWasmHost` in `tools/mini-game.ps1`.
- Wire `backend_policy.js` into `minigame/runtime/runtime.js` and add `minigame/runtime/metal.js` direct native Metal bridge adapter; ship both as runtime hosts in `minigame/package.mjs`.
- Add `minigame/tests/metal.test.mjs` and `--allow-wasm` trusted local export mode to `minigame/tests/verify-package.mjs`.

## Capabilities

### New Capabilities

- `minigame-wang-embed-abi` defines the mini-game wang-embed gameplay ABI and multi-backend host selection.

## Impact

BPK/BE4 update flow and package layout stay compatible; official IDE builds and WeChat iOS/Android real-device acceptance remain hardware-dependent.
