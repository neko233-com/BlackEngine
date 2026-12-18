## 1. Editor changes
- [x] 1.1 Bound manifest, history and document operations and test save conflicts.
- [x] 1.2 Save guarded local drafts, recover explicitly, protect pending edits on close.
- [x] 1.3 Verify workspace context restoration after a detached window.
- [x] 1.4 Measure cached hierarchy and browser paths with correctness checks.
- [x] 1.5 Validate the native workspace and record outstanding work.

## 2. Further qualification
- [ ] 2.1 Compare equivalent workloads on the same machine with a pinned Unity and CoreCLR installation.
- [ ] 2.2 Exercise long sessions, forced interruption and real project recovery under disk and memory pressure.
- [ ] 2.3 Fix long-edit working-set growth: headless 100-frame redraw grows 121.50 → 174.71 MiB; Tick ~13 KB/frame, Draw ~515 KB/frame, linear in per-frame hit ids and dynamic strings; discarded AOT strings leak ~223 B each (WangStr has no RC/arena yet). Reclaim strings in AOT or cache per-frame hit ids/labels in the editor; re-run `editor_bench.ps1 -Headless` and the WGL bench before closing.
- [ ] 2.4 Extend guarded draft recovery to visual panel/canvas designers, pending input fields, device and asset settings (currently only scene/game document drafts are covered).
