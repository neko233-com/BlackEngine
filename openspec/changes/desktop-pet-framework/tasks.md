## 1. Library

- [x] 1.1 Write failing tests for display changes, scaling, drag, capture cancellation and time partitioning.
- [x] 1.2 Implement the Wang core and verify the focused tests in VM and native modes with strict ownership checks.
- [x] 1.3 Compile the original procedural preview and verify its windowless status entry.

## 2. Native acceptance

- [x] 2.1 Verify the HD back buffer and automatic exit.
- [x] 2.2 Verify macOS window state, mouse-ignore transitions, alpha and exit.
- [ ] 2.3 Verify physical pointer input across two real displays and an actual click reaching an underlying window.
- [ ] 2.4 Run HD acceptance on Windows and Linux hosts.

## 3. Shaped windows

- [x] 3.1 Test window bounds, row merging, negative coordinates, capture cancellation and session routing before implementation. Initial strict test reported the missing WindowShape.wang.
- [x] 3.2 Add opt-in Win32 and X11 shape adapters for the caller's own disposable preview, reusing Cinder and the existing pointer capture.
- [x] 3.3 Run the windowless status and silhouette smoke checks plus VM/native contract tests. On macOS the demo passed ownership over 22 modules. The three tests passed on both backends. Native --smoke reported windows=0 poses=3 taps=1 maxRuns=540 and verified RGNDATA and XRectangle fields.
- [ ] 3.4 Verify actual window placement, visual shape, clicks and stacking on Windows and X11 machines.
