## 1. Export
- [x] 1.1 Compile isolated project gameplay into a CommonJS factory without changing normal Web builds.
- [x] 1.2 Assemble platform configuration, selected resources, and host; enforce identity, path, size and output boundaries.
- [x] 1.3 Document builder scope and add regression cases.

## 2. Verification
- [x] 2.1 Exercise valid and invalid package inputs and validate OpenSpec.
- [x] 2.2 Run both platform hosts against compiled gameplay.
- [ ] 2.3 Confirm IDE/device behavior separately; no upload.

## Windows x64 evidence

- `tools/test-mini-game.ps1`: 15 invalid input refusals; each output passed independent inspection, media round trips and corruption cases. Both exports omit AppID. Local report: `build/mini-games/a0b3082c9c864082956a1795c011071e/results.json`.
- Runtime probes on those packages (simulated wx/tt APIs and WebGL replay): landscape WeChat 1,345,326 bytes, 8 ticks, 117 sprites; portrait Douyin 1,345,285 bytes, 16 ticks, 124 to 137 sprites.
- Standard Web gameplay build: 1,380,969 byte gameplay.wasm, 117 sprites, two cues. Web Node tests 32/32. No IDE import or device claim.
