## Decisions

The gameplay tests feed key tokens and inspect ticks. The native probe compiles separately with the normal optimized build-bin route. Its macOS event source posts only to the foreground application's own queue immediately before polling. It measures a controlled scheduling point and cannot estimate human input latency.

Each round starts in reach, opens a field and strikes. It posts a second attack during the first hit stop and a dodge during the next stop. It tracks one event until the first present return after the requested transition. An old attack still animating when a combo command is accepted does not count as the new slash. The probe retains the fixed-step accumulator across rounds and rejects lost focus, changed dimensions, missed windows and step overflow. The real-clock player reports sample overflows separately from lifetime totals.

The player and probe share Presentation.wang. The probe records monotonic timestamps outside Combat. It sorts samples after shutdown. The physical keyboard, display scan-out, GPU completion and compositor remain unmeasured.

FrameProfile preallocates room for warmup and the bounded run. Adjacent timestamps span the entire interval between present returns, including bookkeeping and test event injection. Only the probe enables in-pass timestamps. It tracks new GUI labels below the pinned cache eviction bound and post texture allocation by size changes. The present interval includes the pending GUI flush and native buffer exchange. No explicit GPU synchronization is added.

The player interleaves each ability label and cooldown bar. Grouping reduced shape flushes but raised whole-frame P95 in all six pairs. Only the comparison probe opts into grouping. The swap setting is unchanged.

The bounded cancel replay schedules input edges by outer tick from the default spawn. The player samples the same action map and advances through its usual fixed-step loop. An audit folds combat hashes at each step, including frozen ticks. Tests compare every state hash with the one-step sequence, inject an empty frame followed by eight steps and check recovery when each clock resumes. The audit excludes render timing.

## Compatibility

Receiver methods in Actions and FixedTick retain alias behavior. Demo3D owns the stable in-place sort inside the renderer. Distinct reported locations and distinct unresolved causes are tracked separately. Locked dependency sources remain untouched.

The independent shared-reference tests keep the original owner alive. Read and clear have separate lists and observe counts through weak references. Neither the candidate nor the installed compiler passes both native assertions. No shared field migration is enabled.

HudAB runs AB, BA and AB in one window. It compares interleaved and grouped ability draws with a complete 180-frame replay before every 180-frame sample. The player and comparison share the tape. The clock, post effects, dimensions, foreground checks and swap policy stay fixed. Host draw and present durations are distinct, with pending geometry counted before present. The backend exposes no separate GPU completion or display timestamp.

The melee replay keeps the duel's primary target and advances two independently positioned flankers in spawn order on each world step. Each owns its windup, recovery, fractional clock and two reusable poses. The lock camera follows the primary pair and widens for the flankers. Local slowdown uses each enemy's own position. The next outer tick freezes all three clocks after a hit.

The visual gate consumes unscaled microseconds. A rejected hit still refreshes HUD feedback. Mixing happens between displayable colors after glow and edge filtering. The proof mode samples the same pose at zero, half and full gain and restores zero before presentation. The timed mode keeps default effects and full geometry, warms up for one encounter and measures two more with no readback. Host frame intervals span consecutive returns from present.

The frame recorder separates host bookkeeping, input, simulation, geometry, camera, world submission, postprocessing, HUD and present. It checks each interval before computing any percentiles. The comparison alternates AB, BA and AB with a complete warmup and one full encounter per sample. The candidate skips the four axial ink samples when the pulse weight is zero. Default A stays enabled because the pooled P95 and P99 did not improve.

The controller replay keeps a separate action queue and device identity for the mapped controller. The keyboard continues to supply the local field. Device replacement discards uncommitted controller edges and starts a new held-state baseline. Both sources advance only at the fixed simulation boundary. Physical discovery and analog mapping remain host responsibilities.

Session owns both sources and the fractional microsecond conversion remainder. A keyboard-only player starts without a controller requirement. Once a device is selected, loss pauses the session until a valid device returns. Keyboard edges from the disconnect frame survive. While waiting, only Escape can enqueue a new edge. Losing the window clears both host queues. Neither case rewinds accepted commands or integrates the paused wall time. The first resumed sample establishes a baseline with zero simulation time.

The separate AppKit test executable uses the same session, renderer and combat step. It transfers key-window focus between two windows in one process. It injects only in-process keys, mapped device samples and scripted deltas. Replay.Audit and per-tick comparisons verify the 480-tick result. Capture compares the pause indicators and the restored pose at a fixed presentation age. The normal player does not import test event producers.

Stress mode uses the same player and locks the original target. Additional enemies occupy preallocated pose pairs in stable order. They use the flank combat rules and the same warrior mesh and warnings. The camera fits all positions. Each 300-frame window contains 600 fixed inputs. A terminal fight restarts before the next input, without extending the window or clearing its trace. One warmup window establishes the expected digest. Measured windows must match it. The feedback gate uses unscaled host time, so pulse counts can vary independently of the simulation.

The host reports CPU intervals between returns from present and CPU time in that call. The pinned AppKit backend supplies no GPU completion or display timestamps. Count windows above budget separately from the pooled distribution. Keep focus checks, full rendering, normal HUD order and the existing non-stress defaults.

The geometry experiment paired three 300-frame measurements per path after one warmup per path. Cached unit directions increased the number of host intervals above 16.67 ms at all four loads. Keep direct evaluation. A separate pressure-proof entry checks the recorded inputs in VM and native, then compares five fixed poses per load to the Apple M4 readbacks. The comparison probe runs outside the timed path and does not link into the player.

Output acceptance compiles one test-only executable and starts it twice. The first process samples CPU call boundaries without readback. The second verifies a double-buffered GL context and reads only the back buffer, with no swaps. Both resolve the screen of their own window and verify the same 600-tick melee trace. The host mode and actual display cadence are distinct fields. A nominal rate never establishes sustained 120 Hz.

At fixed hit and cooldown poses, the second process compares the composition with the effect enabled, disabled and disabled with an active pulse age. A separate control removes only the short HUD timer. Optional local FFmpeg analysis consumes temporary RGBA frames at the authored replay cadence. Both streams and all intermediate files belong to one guarded lease. Keep numerical summaries only.
