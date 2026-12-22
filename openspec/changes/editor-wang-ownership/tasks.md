## 1. Current entry

- [x] Record the current compiler and group the real Editor ownership report by file and cause.
- [ ] Migrate native editor state changes to the owning model and verify affected actions.
- [ ] Verify rendering and UI ownership at their independent entry points.
- [ ] Verify project and package settings, including explicit module initialization.
- [x] Verify the composed Editor entry including reachable engine, embedded and pinned dependencies. The macOS Release check passed with 210 modules, 5,289 functions, 486 structs and zero ownership diagnostics.
- [ ] Validate the native graphical workflow on its supported host.

## 2. Compiler selection and host boundaries

- [x] Reproduce historical compiler selection, Demo fallback and the Editor override in an installed tree. Verify refusal and recovery with `scripts/test-wang-resolver.ps1` in a disposable fixture. Its installed manifest is a test double.
- [x] Exercise a real Full staging tree with `tools/test-desktop-ready.ps1 -Model <file> -Context`. Check first launch, project reuse, the verified offline compiler digest and offscreen readback on macOS arm64.
- [x] Verify the four `AssetRefactor` cases in `editor/tests/Host.test.wang` on both VM and native. Reject invalid paths without running the script.
- [ ] Exercise F2 and move from a real Windows Editor window through script completion and Project refresh.
- [ ] Verify the equivalent desktop staging workflow on Windows and Linux.
