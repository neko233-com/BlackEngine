## ADDED Requirements

### Requirement: wang-embed Web gameplay ABI without C++ emitter

The Web gameplay compiler SHALL build the current Wang Release wasm bundle, append the compiled source bundle, and provide a host adapter exposing the `_BEGame*` surface required by `web/game.mjs`.

#### Scenario: Formal -Game package and hardware input

- **WHEN** `tools/test-web-game-abi.ps1` runs and a `-Game` package is opened on WebGPU
- **THEN** `web/verify-player.mjs` passes `Wang project ABI OK`, `web/gameplay.test.mjs` passes 2/2, and pressing KeyW changes the HUD score deterministically with zero console errors

### Requirement: Deterministic BE-GAME/1 protocol

The protocol SHALL pass `(ticks, buttons)` via the host clock and accept exactly 68 finite pose floats from the pure-Wang game entry.

#### Scenario: GameDemo deterministic pose stream

- **WHEN** `web/examples/GameDemo.wang` runs through `web/gameplay.mjs`
- **THEN** every frame produces a `BE-GAME/1` line with 68 finite floats and `_BEGameFrame` copies them into the guest heap at `outPtr`
