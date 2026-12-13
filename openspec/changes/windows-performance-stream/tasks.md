## 1. Publication

- [x] 1.1 Define and document the fixed layout, units, scope and sampling limitations.
- [x] 1.2 Add bounded single-writer publication, lifecycle checks and measured host phases.
- [x] 1.3 Record actual per-backend calls, particle batches and successful presentations only.

## 2. Verification

- [x] 2.1 Verify strict OpenSpec and engine regressions.
- [x] 2.2 Exercise embedded WGL and D3D12 players, both gameplay templates, nonempty particle batches and pause/step.
- [x] 2.3 Check ring wrap, disabled/standalone behavior, mapping conflicts and shutdown.

## Evidence

Windows x64, 2026-12-13: see [player transport](../../../docs/player-transport.md#性能流复验). Four isolated builds and transport logs: `build/windows/perf-proof-afee110110564c32b29c7341ee08f58e`. Each tested 256 slots, 270+ presents, a held step and normal close. This is player-side evidence; Editor controls, live device removal and linked gameplay were not exercised by this probe.

`pwsh -NoProfile -File tools/be.ps1 test` passed 809 interpreter and 809 native tests (116 native files, zero unsupported). Logs: `be-test.log` and `openspec.log` under the same build directory. These builds precede any subsequent changes to frame pacing.

## Embedded pacing rerun

2026-12-13 Windows x64, after adding the deadline timer: four fresh gameplay projects under `build/windows/perf-pacing-1fae4f1574a04fb0a1617da7384b640e` passed Build (60 GPU readbacks per 2D build, 75 per 3D build) and `tools/windows/test-player-transport.ps1 -Controls -Performance`. All four published 273 successful presentations, with 32 paused tick-0 records and 224 paused tick-1 records in the final ring. The session identifiers below refer to `build/windows/transport-proof/<session>/performance.json`.

| Project | Particles at tick 1 | Mean / p95 / max interval (ms) | Session |
| --- | --- | --- | --- |
| demo2d-wgl | 48 Canvas | 16.669 / 17.116 / 23.428 | `29690b877c774e19a4e7f5cc96fac372` |
| demo3d-d3d12 | 48 world | 16.669 / 17.167 / 18.650 | `ad32e9827dcb4a0aa6299c0921ccaddc` |
| demo2d-d3d12 | 0 | 16.667 / 17.140 / 18.094 | `232fe824b07f469387b8173ef6720fb1` |
| demo3d-wgl | 0 | 16.669 / 17.122 / 31.214 | `2863e78075fc49978f0803796fabdeb4` |

A separate read-only observer retained each mapping until player shutdown and exported its final 256 intervalUs values to `<project>-pacing.json` in the new build directory. P95 is the 244th ordered value. These 640×360 paused, single-step measurements are not full-play performance, a scanout guarantee or proof of the fallback path. Timer failure and breakpoint stalls were not injected.
