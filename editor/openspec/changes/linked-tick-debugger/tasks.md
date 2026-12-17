## 1. Linked playback
- [x] 1.1 Implement held ticks, step and resume for frame and state pairs.
- [x] 1.2 Verify independent transport, real paired windows, protocol and disconnect behavior.
- [x] 1.3 Document scope and validate OpenSpec.

## 2. Evidence
- Wang interpreter and native: 211 tests each. Includes invalid replies, unsigned hash bounds, a 60-step queue, and synthetic pose/VFX divergence. The mismatch branch was unit-tested, not a deliberately desynchronized live room.
- verify-network-duo.ps1: frame WGL 3D with particles and restart (32,005 ms first hold); frame WGL 2D; state D3D12 3D with particles. Both views had matching image hashes at pause and after one step. Independent WGL and D3D12 pairs and solo regressed separately.
- D3D12 2D frame mode with Canvas particles also passed the in-script cross-seat pixel checks.
- Windows x64 only. No cross-platform multiplayer, prediction, authenticated public relay or full world-state comparison is implied.
