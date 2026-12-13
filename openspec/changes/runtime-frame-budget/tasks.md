## 1. Measurements
- [x] 1.1 Measure Windows GPU games.
- [x] 1.2 Measure MuMu Android games using isolated identities.
- [x] 1.3 Measure hardware WebGPU games.
- [ ] 1.4 Measure Apple GPU games on physical devices.
## 2. Shared
- [x] 2.1 Native CPU allocation probe, compare baseline and optimized full game outputs.
- [x] 2.2 Validate reports, compute distribution, memory and optional budgets with rejection tests.
- [x] 2.3 Document and run integration gates; review unverified limits before archive.

## Evidence (2026-12-12)

See [frame budget](../../../docs/frame-budget.md) and build/frame-runs/abe6e16b8f794c5fa40fbd2c86c4baad. All six 1,800-frame reports passed the 20 ms p95 / 32 MiB growth check. A separate zero-long-interval gate failed (MuMu 12/1 and Web 1/0 for 2D/3D). Engine suites passed 781/781 each. The Windows Apple bridge check is not a device run. Keep open for hardware validation.
