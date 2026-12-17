## 1. Workspace

- [x] 1.1 Reuse the dock tree to compute feasible targets and recheck dimensions
- [x] 1.2 Navigate, reveal and drag across hidden tabs without persisting previews
- [x] 1.3 Keep a bounded history independent of scene edits and preserve conditional writes
- [x] 1.4 Resolve chained theme variables with typed fallbacks across viewport widths
- [x] 1.5 Preserve adaptive outer widths during middle divider drags and implement local divider reset for presets and custom trees

## 2. Verification

- [x] 2.1 Verify pure modules on the interpreter and native compiler
- [x] 2.2 Replay 2D and 3D workspaces at three desktop resolutions and verify source hashes
- [ ] 2.3 Verify real pointer capture, keyboard chords and GPU composition with the private GUI package
- [ ] 2.4 Verify tear-off windows, cross-monitor docking and recovery after a display disconnect
- [x] 2.5 Check adaptive and reordered columns, classic slots and custom split balance in the interpreter and native layout suites
- [ ] 2.6 Verify double-click timing and capture loss on a real editor window with the private GUI package

## 3. Layout scenarios

- [x] 3.1 Parse bounded docking, cancellation, resize, undo and relationship checks.
- [x] 3.2 Collect geometry, step results and original resolution frame evidence for 2D and 3D projects.
- [ ] 3.3 Exercise layout scenarios through a visible native editor and compare against the recording host.

## 4. Outer edges and whole groups

- [x] 4.1 Offer feasible outer placements in the picker and drag guides, and prevent local operations behind disabled guides.
- [x] 4.2 Preserve tab order and active tools on group moves and merges, and preserve the original active tool when pulling out an inactive tab.
- [x] 4.3 Verify group ownership, cancellation, undo, redo and full edge geometry in isolated 2D and 3D replays.
- [ ] 4.4 Check capture and native child-window occlusion with the private GUI and a live player.

## 5. Portable workspace files

- [x] 5.1 Validate a single canonical frame and save a new local BEL without private snapshots or titles.
- [x] 5.2 Resolve a detached panel preview, refresh it on request and reject stale confirmations. Exercise cancel, confirm, undo and redo through recorded input.
- [x] 5.3 Export layout evidence per capture and reimport the same grouped file in both templates at three sizes.
- [ ] 5.4 Exercise the native open and save dialogs, shell focus, cancellation and player occlusion with the private GUI.

## 6. Proportional divider gestures

- [x] 6.1 Snap within adjacent columns or local subtrees, enforce pane minimums and retain the original grab point.
- [x] 6.2 Draw a live size readout and expose the realized percentage to layout plans.
- [x] 6.3 Verify the 1920×1080 preset and nested split in recorded 2D and 3D workspaces. Compare preview and released rectangles and recheck undo, redo and cancellation.
- [ ] 6.4 Verify native pointer capture, modifier transitions and live player overlap using the private GUI.
