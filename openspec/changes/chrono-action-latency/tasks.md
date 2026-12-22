## 1. High-speed action checks
- [x] Separate event pumping, window eligibility, key sampling, action mapping and per-tick input costs on the [18-enemy trace](../../../examples/ChronoArena/InputProfile.md). Keep the single-window trial opt-in after three matched pairs.
- [x] Verify five movement, combo, evade and time-domain cases in VM and native.
- [x] Build test events separately from the optimized player. Exercise 12 foreground rounds per run and verify all 48 ordered event milestones.
- [x] Record two action runs, real-clock player intervals and fixed combat replay including tail frames on Apple M4 at HD.
- [x] Verify integrated hit feedback and the separate native key mapping probe.
- [x] Classify the 42 entry diagnostics, remove invalid receiver writes and borrowed sorting, and retest identity and picture hashes.
- [ ] Resolve the remaining live-reference ownership diagnostics, including pinned dependencies.
- [x] Identify both toolchains and run a standalone retained-reference regression with strict checks, VM and native.
- [ ] Pass retained-reference lifecycle assertions on both toolchains in native mode.
- [x] Alternate the two HUD orders under matched replay, warmup and presentation settings.
- [x] Restore interleaved HUD rendering by default and keep grouping opt-in for comparison.
- [x] Verify both sides of the cancel and command expiry boundaries.
- [x] Match a default-spawn action replay across render cadences in VM and native, then verify via the regular HD player.
- [x] Exercise a moving locked-target encounter with two independently attacking flankers and verify the original duel.
- [x] Verify pulse limits, reduced mix and disabled output, including identical combat traces.
- [x] Record a bounded HD sample with threshold exceedance counts on the regular player.
- [x] Attribute every measured melee interval, including the longest frame, to disjoint host phases.
- [x] Compare a single rendering change on the identical trajectory, verify readback and record the default decision. Keep A after three matched pairs.
- [x] Replay a mapped controller disconnect before and after simulation acceptance, including concurrent keyboard input and device replacement.
- [x] Verify a native two-window pause, half-tick preservation, mapped reconnect during hit stop, restored pixels and matching state on each of 480 ticks.
- [x] Verify keyboard and mapped controller reset retain active enemy settings, including a held reset across reconnect.
- [x] Report focusAndMappedReconnect independently of physical device evidence in the automated acceptance result.
- [x] Inspect the pinned AppKit presentation path and identify GPU completion and display intervals as unavailable.
- [x] Run bounded HD stress on the regular player with configurable enemy slots, fixed-step restarts, optional host-paced flashes, window counts and pooled host timing. Verify the three-enemy trace and 480-tick replay.
- [x] Check offline percentile ranks on 7200 shuffled samples without modifying timeline order, in VM and native.
- [x] Compare fixed direction caching at 3, 15, 17 and 18 enemies with paired AB, BA and AB windows. Reject the candidate and verify the restored player binary against the previous SHA-256.
- [x] Verify all 600 input steps in VM and native per load, cross-check 20 native HD readbacks, and reject a mismatched reference using a temporary test copy.
- [x] Inspect the OpenGL context and the window's current display mode before and after both acceptance runs. Record 240 CPU intervals after warmup and distinguish unknown display metrics.
- [x] Verify the disabled output, hit indicator, effect overlap, cooldown suppression and expiry in a separate back-buffer capture. Analyze two 72-frame streams with the local FFmpeg filter.
- [ ] Observe display intervals and missed refreshes on an actual 120 Hz mode with presentation evidence.
- [ ] Complete photosensitivity compliance assessment beyond the short offline comparison.
- [ ] Separate native event polling, foreground key reads and replay mapping on frames with a long input phase.
- [ ] Verify controller discovery, physical input, unplug and reconnect on target hardware.
- [x] Record cold setup, warmup, measured stage timings and resource changes for the longest frame of a bounded HD run.
- [x] Compare shape batching at HD with the same probe, verify six PNGs and record both the HUD improvement and frame P95 regression.
- [x] Check the embedded PNG fix with an isolated Wang CLI while preserving the GUI lock. The alternate CLI reports 11 violations. The installed release still reports 12.
- [ ] Isolate slow frames under sustained load and measure physical key-to-display latency.
- [ ] Verify 4K, other desktop hosts, mobile and Web separately.

[Commands, metric boundaries and results](../../../examples/ChronoArena/Acceptance.md)

[Fixed-step replay, window boundaries and HD player evidence](../../../examples/ChronoArena/Replay.md)

[Three-enemy replay, pulse readback and bounded HD intervals](../../../examples/ChronoArena/Melee.md)

[Matched player frame profiles](../../../examples/ChronoArena/FrameBudget.md) and [controller replay command](../../../examples/ChronoArena/README.md)

[Sustained encounter measurements and limits](../../../examples/ChronoArena/Pressure.md)

[Geometry experiment and retained pressure checks](../../../examples/ChronoArena/GeometryAB.md)

[Host and composite output acceptance](../../../examples/ChronoArena/Output.md)

[Compiler identity, failing native reference assertions and six matched HUD blocks](../../../examples/ChronoArena/Verification.md)
