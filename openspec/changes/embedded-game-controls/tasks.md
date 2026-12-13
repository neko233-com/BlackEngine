## 1. Windows host and transport
- [x] 1.1 Extend the embedded transport, separate keyboard input and preserve focus and audio semantics.
- [x] 1.2 Count successful WGL and D3D12 frames with bounded rolling storage and document the protocol.

## 2. Verification
- [x] 2.1 Validate OpenSpec and rebuild Windows project players for both backends.
- [ ] 2.2 Verify independent seat controls, shortcut forwarding, focus transitions, mute during playback and counters across pause, visibility and linked sessions.

Windows x64, 2026-12-13: OpenSpec strict passed. Both `tools/windows/test-player-transport.ps1 -Controls` runs passed: `build/windows/transport-proof/a3b9357bcef3482b8e0e517dee8edc51` (WGL) and `71d4f9913c9541839aa544fda81754fe` (D3D12). Single embedded WGL player acknowledgements, presentation count and actual child pixels verified by Editor `verify-solo.ps1 -Split`. Earlier independent and linked probes are recorded in Editor game-viewport-profiles/verification.md. These results do not establish measured audio amplitudes for active voices across device recreation.
