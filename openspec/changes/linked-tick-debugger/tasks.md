## 1. Linked playback
- [x] 1.1 Implement held ticks, step and resume for frame and state pairs.
- [x] 1.2 Verify independent transport, real paired windows, protocol and disconnect behavior.
- [x] 1.3 Document scope and validate OpenSpec.

## 2. Evidence
- Real relay: tools/test-sync.ps1 -HoldSoak (125 seconds). Protocol: 32 cases in tools/windows/test-sync-protocol.ps1. Offline controls: keys, steps and play in tools/windows/test-player-transport.ps1.
- Native paired tests with particles: 2D WGL, custom 3D D3D12, frame/state 3D D3D12. Sibling Editor verify-network-duo.ps1 confirmed the tick/pose barrier, diagnostics, long pause, step, resume, disconnect and restart.
- Windows x64 only. No cross-platform multiplayer, prediction, authenticated public relay or full world-state comparison is implied.
