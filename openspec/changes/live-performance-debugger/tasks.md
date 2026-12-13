## 1. Implement
- [x] 1.1 Bound and validate frame stream; handle stop, freeze, resume and new sessions.
- [x] 1.2 Add native Performance dock, Window command and frame inspection.
## 2. Verify
- [x] 2.1 Exercise the data model, both Wang backends and strict specs.
- [x] 2.2 Capture real 2D WGL and 3D D3D12 solo sessions, Full HD or larger.
- [x] 2.3 Build, verify MSI, install locally and check maximized registered workspace.

## Evidence
- Build: build/studio-release-6722d7fc9d4a46aa9e15ef44646800e2. MSI proof build/msi-2eea50951afb48ed891753b83af9cb0d; toolbar and repro build/toolbar-package-8fbd1bc9d76c437a99846e24136e4f32. Installed locally, StudioMain reopened maximized, verified install log in the build directory.
- Windows Editor: 413 interpreter and 413 native, no skipped/unsupported tests. 50 strict items. Logs: build/damage-batch-f204e46eb1ce4382822fa8efc2f9e630.
- Full HD, native child 886 × 406. Initial observations in build/perf-ui-a37ce378f4f044beb01ba958434f53a0 (about 33 FPS, short capture). After Windows pacing adjustment: build/perf-ui-ba35be7f8e7043179207b9b61ccbc5b3. 120 consecutive intervals per backend, WGL 2D 60.004 FPS (p50 16.6295 ms, p95 17.074 ms), D3D12 3D 59.996 FPS (p50 16.698 ms, p95 17.011 ms). Includes live/held/stopped/restarted sessions. Not a device-wide benchmark.
- Layout: build/layout-ui-61ad2add7579415fa1a12c06123f9c2e. Native 1920 × 1080 and 2560 × 1440, both dock arrangements, divider capture, cancel, persisted size and locked profile. Small boundary session excluded. Solo regressions -Split, -Aspects and -Damage: build/perf-regression-0057311cfa994659a9a999fce99511e8.
