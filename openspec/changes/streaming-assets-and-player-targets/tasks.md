## 1. Local implementation
- [x] 1.1 Add authenticated streaming reads, CLI and a bounded Wang envelope handoff.
- [x] 1.2 Verify compression decisions, range reads, interruption, wrong key and corrupt inputs.
- [x] 1.3 Verify sprite LOD, clipping and KTX 1 mip chains in both Wang modes.
- [x] 1.4 Verify WebGPU preference and WebGL2 startup in an offline browser.
- [x] 1.5 Stage the optional iOS fallback with matching BE2 content and check refusal for signed updates.
- [x] 1.6 Replay Inspector order and Console docking in the 2D and 3D workspaces.

## 2. Remaining integration
- [ ] 2.1 Validate iOS Swift and Metal on Xcode, macOS player and Android device decoding.
- [ ] 2.2 Exercise WeChat DevTools and a documented native Metal provider where available.
- [ ] 2.3 Integrate and test the trusted Wang publisher host, external key distribution and signed bundle release policy on each player.
- [ ] 2.4 Add mesh simplification and alpha-capable texture cooking with target-device quality budgets. Progress 2026-12-20: BC7 mode-6 RGBA alpha cooking + premultiplied alpha-weighted mips in `TexturePack` (VM/native `TexturePack` 7/7, `TextureBc7` 8/8) and pure-Wang deterministic vertex-clustering `MeshSimplify` with triangle budgets (`MeshSimplify.test.wang` VM/native 3/3) landed; device-specific mesh/texture budget calibration on target hardware remains external.
