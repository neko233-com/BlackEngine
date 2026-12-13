## 1. Implementation
- [x] 1.1 Implement WebGPU renderer, teardown and diagnostics.
- [x] 1.2 Enforce export and inspection contract.
- [x] 1.3 Update documentation and editor integration.
## 2. Evidence
- [x] 2.1 Test failure paths, lifecycle, export and inspection for both targets.
- [x] 2.2 Replay both packages with hardware readback under simulated hosts.
- [ ] 2.3 Verify each platform developer tool and device separately.

## Windows evidence (not platform certification)
- 33 runtime tests; tools/test-mini-game.ps1 exported landscape and portrait packages and rejected 15 invalid requests. See build/mini-games/599ed08670444ef8be43e0013a62b761.
- CharmArena packages: 2,655,401 bytes (WeChat), 2,655,376 (Douyin). Simulated wx/tt, real Edge WebGPU NVIDIA adapter. 2 packages × 2 atlas paths × 5 frame readbacks, plus separate arcade replay. See build/minigame-webgpu-312c52e0956545c4af731bb8684ecd6e.
