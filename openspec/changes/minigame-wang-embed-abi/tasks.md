## 1. Gameplay ABI

- [x] 1.1 Extend `src/game/GameProtocol.wang` with bounded tape encode/decode and persistent wasm-FS input tape.
- [x] 1.2 Generate `WangWasmEntry.wang` in `web/compile-game.ps1 -MiniGame`; emit `gameplay.js` via `minigame/package-gameplay.mjs`; replace retired gate in `tools/mini-game.ps1`.

## 2. Backend policy integration

- [x] 2.1 Wire `backend_policy.js` into `minigame/runtime/runtime.js` and ship `backend_policy.js`/`metal.js` via `minigame/package.mjs`.
- [x] 2.2 Add `minigame/runtime/metal.js` + `minigame/tests/metal.test.mjs` and `--allow-wasm` to `minigame/tests/verify-package.mjs`.

## 3. Verification

- [x] 3.1 `tools/test-mini-game.ps1`: WeChat/Douyin full export + simulated host with real Wang gameplay replay, `rejected=22`.
- [x] 3.2 `node --test minigame/tests/*.test.mjs`: 104/104 pass.

## 4. Hardware follow-ups

- [ ] 4.1 WeChat iOS high-performance+ native Metal bridge device validation and frame readback.
- [ ] 4.2 WeChat Android WebGPU and Douyin WebGPU real-device validation and BE4 signed update readback.
