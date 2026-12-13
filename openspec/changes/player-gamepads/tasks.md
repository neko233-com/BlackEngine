## 1. Runtime
- [x] 1.1 Windows XInput adapter and integration test
- [x] 1.2 Android controller adapter and integration test
- [x] 1.3 Web standard mapping and WebGPU verification
- [x] 1.4 Apple GameController adapter and both template exports
- [ ] 1.5 Run Apple builds on device and test controller handling
- [ ] 1.6 Verify physical controllers, hotplug and focus across targets

## Verification scope
See [player-gamepads](../../../docs/player-gamepads.md) for commands, sample IDs and evidence. Windows: simulated XInput samples, native WGL readbacks (91/87). Android: 40 JVM snapshots and two installed MuMu games with ADB input. Web: two host tests and Edge hardware WebGPU with simulated Gamepad API samples (18/26 checkpoints). These are not physical-controller tests.

iOS: exported demo2d and demo3d using GameController; checked target metadata and Swift sources, ran the two exported Wang C ABIs with MSVC. See build/ios-gamepads/ff315de871c14e099eb6f6cc30e1fb4d/report.json. No swiftc, Apple SDK, device, or physical controller here. The Mac-only archive and the Swift probe remain unexecuted.
