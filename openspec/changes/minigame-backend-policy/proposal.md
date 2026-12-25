## Why

WeChat mini-games run across iOS and Android hosts with different GPU access. Tuanjie Engine scenarios need iOS native Metal first with WebGPU fallback, Android WebGPU, and Douyin WebGPU-only. The existing `auto` policy did not model direct Metal.

## What Changes

- Add `minigame/runtime/backend_policy.js` with deterministic backend selection from platform, OS, requested backend and host capabilities.
- Allow `backend: "metal"` for WeChat in `minigame/settings.mjs` and `tools/mini-game.ps1`; Douyin remains WebGPU-only.
- Add tests for iOS Metal → WebGPU → WebGL2 fallback, Android WebGPU and Douyin strictness.
- Document the Tuanjie-like policy and the direct Metal bridge boundary.

## Capabilities

### New Capabilities

- `minigame-backend-policy` defines multi-backend selection and fallback diagnostics for WeChat and Douyin mini-games.

## Impact

Policy and packaging settings are implemented and tested. Direct iOS Metal rendering requires the WeChat/Tuanjie high-performance+ native bridge; this repository does not pretend a browser WebGPU implementation is direct Metal.
