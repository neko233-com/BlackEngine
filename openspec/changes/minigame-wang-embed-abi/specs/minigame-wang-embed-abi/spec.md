## ADDED Requirements

### Requirement: Mini-game wang-embed gameplay ABI

The mini-game export SHALL compile staged Wang gameplay to a BE-GAME/1 wasm bundle packaged as a single-file CommonJS `gameplay.js` without the retired C++ emitter.

#### Scenario: Full disposable demo2d export

- **WHEN** `tools/test-mini-game.ps1` runs
- **THEN** WeChat and Douyin packages pass `package.mjs --inspect`, `inspect-export.mjs`, `verify-package.mjs --allow-wasm` (real Wang gameplay replay with `sprites=117`, `draws=5`, `postDraws=5`) and 22 rejection cases

### Requirement: Multi-backend selection and direct Metal bridge

The runtime SHALL follow `backend_policy.js` for WeChat iOS Metal→WebGPU→WebGL2, WeChat Android WebGPU→WebGL2 and Douyin WebGPU-only, activating a direct Metal renderer only when a native bridge exists.

#### Scenario: Policy and Metal adapter tests

- **WHEN** `node --test minigame/tests/metal.test.mjs minigame/tests/backend-policy.test.mjs minigame/tests/runtime.test.mjs` runs
- **THEN** 104 tests pass including iOS Metal selection, fallback reasons, MSL pipeline/draw emission, and existing 60 runtime cases
