## Implementation
- [x] 1.1 Add bilingual settings and conflict-safe editing
- [x] 1.2 Integrate frame replay and verify native output
- [ ] 1.3 Verify foreground slider release through the native editor window. The OS denied foreground activation; the cancellation test does not cover release.

## Evidence
- Editor: 424 tests each in the interpreter and native backend.
- `pwsh -NoProfile -File tests/perf_ui.ps1 -PostCancel`: 1920×1080 WGL 2D and D3D12 3D, preset editing, conflict, slider cancellation, grayscale replay and resume. See `build/perf-ui-3dc9e3de731d4c13bee376d5bb2f51c6`.
