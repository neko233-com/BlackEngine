## 1. Protocol and adapter

- [x] 1.1 Add `src/game/GameProtocol.wang` (`BE-GAME/1`, `EncodeInput`, `ReadInput`, `PoseLine`, `ZeroPose`) and `web/examples/GameDemo.wang`; strict ownership ok.
- [x] 1.2 Add `web/gameplay.mjs` implementing `_BEGame*` over the Wang wasm runtime + appended `BEWANG-BUNDLE/1`.

## 2. Compiler and gate

- [x] 2.1 Replace `web/compile-game.ps1` retired gate with `Assert-BeWasmHost` and emit `gameplay.wasm` + `gameplay.mjs` + `game.mjs`.
- [x] 2.2 Add `web/gameplay.test.mjs` (2/2) and `tools/test-web-game-abi.ps1`.

## 3. Verification

- [x] 3.1 `tools/test-web-game-abi.ps1`: `{"ok":true,"abi":"BE-GAME/1","wasmBytes":1407270,...}`; `web/verify-player.mjs`: `Wang project ABI OK`.
- [x] 3.2 Formal `-Game` package Chrome `apple metal-3`: `state=playing`, `giProbes=864`, `vsmResident=4`, `vgLive=1`, HUD score `1 / 12` → `2 / 12` after trusted KeyW, console errors `[]`.

## 4. Follow-ups

- [ ] 4.1 Migrate existing project templates from the retired C++ emitter entry convention to `GameProtocol.wang` / `BE-GAME/1`.
- [ ] 4.2 Migrate `tools/mini-game.ps1` off its retired gate using the same wang-embed bundle ABI and verify on WeChat devices.
