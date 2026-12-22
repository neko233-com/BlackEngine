## 1. Interactive shelves
- [x] Test safe layout, navigation and transactional routing in VM and native. 17 cases per mode passed.
- [x] Check a native HD window and repeatable render evidence. Apple M4, 1280×720, process-local keyboard events and matching initial/reset CRCs.
- [x] Align integer card bounds across drawing and pointer dispatch and verify the overlapping edge. Both backends improved from 2/4 to 4/4 pointer cases.
- [x] Verify held confirm transitions and update the board on inset changes without a resize. Each backend passed 20 focused cases including the pointer tests.
- [x] Check native landscape and portrait windows, pointer capture and keyboard routing with local AppKit events. M4 at 1280×720 and 405×720, matching reset and refocus PNG pairs.
- [ ] Confirm actual keyboard, mouse and touch hardware on target devices.
- [x] Reject duplicate down events during capture and require independent anchor values. Both targeted regressions failed before the fixes and passed in VM and native afterward.
- [x] Verify the M4 native client at 1280×720 and 3840×2160 with GPU readback, process-local input and two-window focus transfer. The 4K client extended beyond the desktop.
- [ ] Verify full visibility and interaction on a physical 4K display.
- [x] Resolve the eight locked GUI diagnostics in the player and the additional embedded PNG diagnostic in the probe. The player and both probes pass strict checks with v0.4.0 and the rebuilt Wang CLI.

## 2. Inspect a focused item
- [x] Exercise modal input and safe layout in VM and native. Eight tests passed in each mode.
- [x] Read back all four styles, local motion, stationary controls and dismissal in the M4 native probe at 1280×720 and 3840×2160. Board CRCs before and after matched at both sizes.
- [x] Confirm motion on every exposed hand illustration, compare TIDE background and foreground with both layers disabled and measure eye/visor region gradients against linear sampling at HD and 4K.
- [x] Check duplicate dismissal, a fresh click, missing release after focus and layout interruption, and right-button closure. VM and native passed 13 cases per mode including existing inspection and confirmation. Native HD and 4K probes passed the repeated press and recovery with local AppKit events.
- [x] Compare ECLIPSE rear orbit, wing articulation, protected patches, resolution-dependent scale engraving and full six-second loop at HD and 4K. The rider uses the original painting.
- [x] Block keyboard actions through the left release closing inspection. Four new regressions failed before the fix. VM and native each passed 17 focused cases after it. Both M4 window sizes passed local AppKit input checks.
- [x] Check [SOLAR](../../../examples/HandCanvas/README.md#金鳞入水) at HD and 4K with matched head poses, distinct pectoral motion, engraved scales, an unmasked dive control and a six-second loop.
- [x] Compare the four native hand thumbnails to exact area means at HD and 4K. Recheck the motion masks of all eight slots and the complete loop. See [readbacks](../../../examples/HandCanvas/Collection.md).
- [ ] Evaluate separately drawn high-resolution character and scenery layers at close range.

[Commands, controls and validation boundaries](../../../examples/HandCanvas/README.md)
