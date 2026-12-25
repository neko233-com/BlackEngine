## 1. Policy and settings

- [x] 1.1 Add `minigame/runtime/backend_policy.js` and allow `metal` in WeChat settings/CLI; keep Douyin WebGPU-only.
- [x] 1.2 Add `minigame/tests/backend-policy.test.mjs`: 4/4 pass, covering iOS Metal/WebGPU fallback, Android WebGPU, Douyin strictness, host probe and settings validation.
- [x] 1.3 Update `docs/mini-games.md` with the Tuanjie-like backend matrix and explicit direct-Metal bridge boundary.

## 2. Verification boundary

- [ ] 2.1 Run WeChat DevTools / Tuanjie high-performance+ iOS device and Android WebGPU device acceptance; unavailable in this environment. Direct Metal rendering is not claimed without that evidence.
