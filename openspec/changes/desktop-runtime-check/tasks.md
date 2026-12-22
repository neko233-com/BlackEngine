## 1. Focused implementation

- [x] 1.1 Checked pinned GUI v0.4.0 and DesktopGL. Missing DesktopRuntime and OffscreenGL imports reproduced before implementation.
- [x] 1.2 Runtime groups, software and API boundaries, untested state and offscreen availability passed strict VM/native 4/4 each. Native probe ownership covers 15 modules.
- [x] 1.3 Copied only the probe to a leased directory without compiler or package cache, rejected the wrong SHA and verified windowless status.
- [x] 1.4 Apple M4, GL 2.1 Metal - 91.7, rgba8 texture round trip, transparent clear, release and repeat close. See [scope, commands and unverified hosts](../../../docs/desktop-runtime.md). This is the earlier M4 CGL result.

## 2. Recoverable dependency and workspace checks

- [x] 2.1 Use balanced native library lookups and preserve successful symbol resolution after a missing library or export. The macOS native `tests/DesktopDependencyProbe.wang` reported both misses and passed its subsequent lookup.
- [x] 2.2 Add distinct Linux display and GLX session diagnostics. Cover classification, renderer limits, untested states and context availability in `tests/DesktopRuntime.test.wang`. Strict VM and native each passed 4/4 on macOS.
- [x] 2.3 Place dependency and active-context checks around workspace window creation, keeping project-only commands outside the graphics path. Reviewed the ordering in `editor/src/main.wang`.
- [x] 2.4 Run `pwsh -NoProfile -File ./tools/test-desktop-runtime.ps1` on macOS. The isolated prebuilt probe matched the default status and rejected an incorrect SHA-256. No GL context was requested.
- [ ] 2.5 Verify actual Windows WGL driver lookup and Linux X11/GLX connection, extension failures and cleanup on their hosts.
- [ ] 2.6 Exercise real workspace creation, activation failure, shutdown and presentation on the target desktops. The isolated probe does not exercise those windows.
