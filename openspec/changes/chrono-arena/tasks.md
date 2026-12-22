## 1. Chrono Arena
- [x] Verify deterministic movement, attack, dodge and time domains.
- [x] Verify input edges and the native control path with in-process AppKit events and an active window.
- [x] Verify optional monochrome response independently from the HUD.
- [x] Exercise the integrated native player and record frame timings.
- [x] Verify a two-joint sash and moving planar shadows in the native 480-tick duel, check turn and dodge framing and compare HD intervals in AB/BA order. See [rig measurements](../../../examples/ChronoArena/Rig.md).
- [x] Verify a buffered dodge into a rising cut on the synthetic 480-tick tape, including held pose, local time, disabled flash, moving shadows, near-wall visibility and HD AB/BA intervals. See [counter evidence](../../../examples/ChronoArena/Counter.md).
- [x] Compare normal, hitstop and local field transitions against a per-step combat reference. Verify off-mode HUD decay on the native back buffer and compare 1200 measured HD intervals per pose with three active enemies. See [counter branch evidence](../../../examples/ChronoArena/CounterDelivery.md).
- [x] Attribute the 8330 µs CPU interval overrun to the same frame's stages, profile input on frames already late before present, and compare a single early submission in ABBA order with independent checks of five back buffers. See [budget evidence](../../../examples/ChronoArena/BudgetAttribution.md).
- [x] Verify the [five-file original player](../../../examples/ChronoArena/Candidate.md) on macOS with a strict build, an empty launch directory, 480-tick replay, zero-strength hit marker decay, missing-content diagnostics and a relocated out-of-tree first hit.
- [x] Verify [player flash preferences](../../../examples/ChronoArena/Menu.md) across AppKit startup, attack, pause, resume and a new process. Check missing and corrupt files, VM/native storage and the 480-tick counter replay with a saved nonzero choice.
- [x] Verify [GUID-authored dodge buffering](../../../examples/ChronoArena/DodgeLink.md) through Agent CLI preview, isolated import, rejected batches and a playable six-file candidate. Compare steps 11, 12 and 18 under windows 20 and 6 and preserve the 480-tick tape.
- [x] Align player and flank contact, recovery cancellation and clip time using a [GUID-authored strike offset](../../../examples/ChronoArena/StrikeTiming.md). Verify edited and rejected batches, freeze and slow clocks, both restart paths, the original 480-tick replay and five default back buffers.
- [x] Verify [two contacts and an editable recovery window](../../../examples/ChronoArena/ComboTiming.md) through the shared timing package, v1 compatibility, same-object CLI edits, four rejected batches, VM/native input and HD back buffers. Preserve the 480-tick tape.
- [ ] Measure physical input latency, repeated taps and dodge cancellation under sustained load.
- [ ] Verify Windows, Linux, mobile and Web separately.

[Original frame interval table](../../../examples/ChronoArena/README.md). Apple M4 at 1280×720, real clock P95 10.866 ms, fixed replay P95 10.832 ms. Combat and input VM/native tests passed 14 per mode. [Current player ownership](../../../examples/ChronoArena/Ownership.md) passes with the released GUI lock. The independent general Skin entry still fails.
