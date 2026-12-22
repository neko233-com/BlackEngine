## 1. Native Demo3D
- [x] Verify wall bounds and reference scale in VM and native with six focused tests.
- [x] Launch the regular player in a native Mac window and verify the shared gameplay and rendering path at 1280×720 and 960×720.
- [x] Compare obstructed and corrected backbuffers at the same tick, verify a rapid reversal, lock transfer and scaled HUD anchors.
- [x] Check the existing ChronoArena 480-tick replay without changing its hashes. See [measurements and launcher constraints](../../../examples/ChronoArena/Orbit.md).
- [x] Resolve strict ownership diagnostics for both entries with the released GUI lock and check the native replay entry.
- [x] Launch from the Desktop with an absolute script path and verify 84 native submissions at each of 1280×720 and 3840×2160. Inspect the projected courier, lock and HUD including native-density text.
- [x] Verify shared planar highlight sampling on both triangles of the two affected software-rendered tiles at HD and 4K.
- [ ] Verify physical input and presentation on a 120 Hz display.
