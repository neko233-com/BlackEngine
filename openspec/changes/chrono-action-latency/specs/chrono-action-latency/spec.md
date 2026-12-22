## ADDED Requirements

### Requirement: Attribute native input spikes
The HD stress player SHALL separate event pumping, foreground checks, key-state polling, mapping and per-tick input from simulation, without sampling physical devices while unfocused.

#### Scenario: Slow input and slow frame differ
- **WHEN** the bounded 18-enemy trace completes
- **THEN** the player reports the stages at both the highest host cost and the longest present-return interval, using the original sample indices
- **AND** two step input costs plus the host phase match the frame input total

#### Scenario: Single-window comparison
- **WHEN** the explicit single-window trial has no key window
- **THEN** only a sole visible matching application window can avoid the order query and the active, miniaturized and key eligibility checks still apply
- **AND** normal play retains the original foreground policy

### Requirement: Preserve rapid input across time domains
Chrono Arena SHALL accept input on fixed outer ticks even while combat time is stopped or slowed.

#### Scenario: Held direction and release
- **WHEN** D is held for half a second and released for half a second at 60, 120, 144 or 240 simulated render frames per second
- **THEN** the 120-tick states agree and displacement ends after tick 60

#### Scenario: Buffering during impact
- **WHEN** attacks or a directional dodge are tapped during hit stop in the duel
- **THEN** the combo strikes once per attack and the dodge can cancel recovery using the direction at press time

#### Scenario: Evade and counter
- **WHEN** a player evades a pending strike and buffers an attack during the evade
- **THEN** the counter hits once without taking damage

### Requirement: Distinguish queued actions from presentation
The test-only native entry SHALL measure synthetic posting, action mapping, simulation acceptance, action start and first corresponding present return separately.

#### Scenario: Timed local field duel
- **WHEN** the foreground HD window completes twelve field, slash, buffered slash and dodge sequences
- **THEN** all 48 actions have ordered timestamps, each round has two hits and a recovery cancellation, and the report includes P50, P95, P99 and maximum frame interval

#### Scenario: Invalid run
- **WHEN** focus is lost, a buffered window is missed, the engine drops steps or the bounded probe cannot finish
- **THEN** the run fails without a successful timing report

### Requirement: Attribute frame intervals without forced GPU synchronization
The native probe SHALL separate startup, first present, warmup and measured action frames and account for the entire longest measured interval.

#### Scenario: Long action frame
- **WHEN** the bounded chain completes
- **THEN** the longest frame reports its input, fixed-step, world, post-effect, HUD and present durations, tick and resource activity
- **AND** the sum of non-overlapping stages equals the observed interval, with no screenshot, logging or forced GPU completion in the interval

### Requirement: Qualify shared ownership before adopting it
The example SHALL evaluate ordinary retained references in a standalone Wang regression against the pinned compiler and a separately identified candidate before changing live combat objects.

#### Scenario: Store, read and clear
- **WHEN** a caller keeps an owner and puts a clone in a list, reads the element, then clears the list
- **THEN** the list contributes one strong reference before and after the read and none after clearing it, and the caller's owner keeps the value alive

### Requirement: Compare HUD ordering under matched pacing
The comparison SHALL alternate both orders on the same replay with equal warmup and sampling windows.

#### Scenario: CPU timing only
- **WHEN** a graphics or display timestamp is unavailable
- **THEN** report CPU submission and present-call intervals separately, leaving GPU and physical display times unknown

### Requirement: Replay a buffered cancel from the normal player
The standard Chrono Arena executable SHALL support a bounded replay from the default spawn and use interleaved ability draws by default.

#### Scenario: Cancel after the first hit
- **WHEN** a short directional dodge, follow-up attack, slow and field are sampled during hit stop
- **THEN** both command windows survive frozen ticks, recovery cancels on the first resumed world step and the queued follow-up lands exactly once
- **AND** the local enemy clock retains its fractional phase through the second hit stop

#### Scenario: Changing render cadence
- **WHEN** the same outer-tick inputs are replayed with zero-step and catch-up frames
- **THEN** every combat tick and the final state agree with the one-step reference

#### Scenario: Buffer expires
- **WHEN** an attack or dodge is pressed one world step too early
- **THEN** its window expires without triggering, while the last eligible press executes on the first allowed step

### Requirement: Exercise a locked target and two active flankers
The standard player SHALL replay a moving encounter against three independently clocked enemies, with depth-tested geometry, a camera tracking the player and primary enemy, attack warnings and the ordinary HUD.

#### Scenario: Multiple attackers
- **WHEN** the player cancels recovery into a directional evade and combines global slow and a stationary local field
- **THEN** each enemy chases and attacks using its own position and clock, only enemies in range receive local slow, and all clocks freeze during hit stop
- **AND** the original 480-tick duel retains its replay digest

#### Scenario: Limit repeated flashes
- **WHEN** damage occurs with flash disabled, reduced or full
- **THEN** the screen pulse defaults to off, the reduced mix halves the peak contribution and accepted pulses start at least 500 ms apart on the unscaled visual clock
- **AND** the per-tick combat trace is identical for all settings

#### Scenario: Bounded desktop sample
- **WHEN** the HD player measures the same encounter after warmup
- **THEN** it reports the frame count, P95, P99, maximum and fractions strictly above 8.33 and 16.67 ms between consecutive present returns
- **AND** it excludes image readback from timing and identifies unavailable display and input measurements

#### Scenario: Attribute a slow melee frame
- **WHEN** the normal player profiles the three-enemy replay
- **THEN** account for every measured interval using host bookkeeping, input, simulation, geometry generation, camera, world submission, post, HUD and the present call
- **AND** report the same-frame breakdown for the maximum interval without assigning a CPU call duration to the GPU or display

#### Scenario: Evaluate a single rendering change
- **WHEN** the same player alternates two paths at 1280 by 720
- **THEN** both paths use identical warmup, trajectory, effects, HUD order, pacing and measurement points
- **AND** verify pixels outside timing and retain the original default unless the whole-frame tail improves

### Requirement: Replay a controller handoff
The sample SHALL accept a single device identity and a mapped eight-bit controller mask independently of keyboard sampling. Connection and focus transitions SHALL establish a fresh action baseline.

#### Scenario: Disconnect before a fixed step
- **WHEN** a pad with a pending press disconnects before simulation accepts it
- **THEN** the unsent pad press is discarded and simultaneous keyboard input survives

#### Scenario: Disconnect after acceptance
- **WHEN** a player buffers an evade in hit stop and replaces the pad with another holding attack
- **THEN** the accepted evade retains its direction, held attack does not fire on connection, and the 480-tick reference trace is preserved

### Requirement: Pause and recover a native session
The player SHALL preserve accepted combat inputs and the fixed-step remainder through native focus loss and loss of a selected mapped controller.

#### Scenario: Transfer focus in hit stop
- **WHEN** another native window takes focus with a half tick accumulated and pending keyboard and controller actions
- **THEN** the host queues SHALL be cleared, the simulation SHALL remain frozen and the first refocused sample SHALL advance zero ticks
- **AND** the restored frame at the same presentation age SHALL match the pre-pause readback

#### Scenario: Reconnect while holding action buttons
- **WHEN** a selected device disconnects during hit stop and another device appears with action buttons down
- **THEN** the waiting frames and the first reconnect frame SHALL advance zero ticks, without repeated reset or attack
- **AND** a later explicit restart SHALL preserve the active enemy damage and hit-stop settings
- **AND** the native probe SHALL match the original 480-tick trace and SHALL identify the controller input as mapped data

### Requirement: Sustain an active encounter under increasing load
The native player SHALL support a bounded stress replay of 3 through 96 enemies at HD with one warmup window and 4 through 24 measured windows of 300 frames.

#### Scenario: Reinforcements defeat the player
- **WHEN** the player dies before the end of a window
- **THEN** the next fixed input SHALL start a fresh fight and each window SHALL still execute exactly 600 inputs
- **AND** each window SHALL have movement, damage, hit stop, dodge cancellation, enemy attacks and advancement of every reinforcement
- **AND** the complete combat trace SHALL repeat across windows

#### Scenario: Measure host frame budget
- **WHEN** the player measures stress with flash disabled or at half strength
- **THEN** optional flashes SHALL be gated by unscaled time and the three-enemy reference trace SHALL remain unchanged
- **AND** the report SHALL separate CPU present time from the full host interval and explicitly identify unobserved GPU completion and display intervals
- **AND** incomplete runs, focus loss, resizing and dropped steps SHALL invalidate the run

#### Scenario: Verify the control and pressure trajectories outside timing
- **WHEN** the pressure proof runs with 3, 15, 17 and 18 enemies
- **THEN** it SHALL verify movement holds, action edges before and after consumption and the corresponding combat trace for each load
- **AND** the native proof SHALL check five HD frames per load and reject a mismatched frame or an unsupported reference renderer
- **AND** the normal player SHALL omit the reference checks

### Requirement: Distinguish host timing from display evidence
The acceptance command SHALL read the active OpenGL context and the display mode for the actual AppKit window, without changing either.

#### Scenario: Only a nominal refresh rate is available
- **WHEN** the display exposes a mode but no presentation timestamps
- **THEN** the report SHALL separate elapsed time before present, time inside present and intervals between returns
- **AND** it SHALL leave isolated wait, GPU completion, display intervals and missed refresh counts unknown even if the nominal rate is 120 Hz

#### Scenario: Final output changes between probes
- **WHEN** mode or renderer differs across the host sample and the untimed capture
- **THEN** the combined evidence SHALL fail the automated gate

### Requirement: Verify flash suppression in the final framebuffer
The acceptance probe SHALL compare full and disabled feedback after postprocessing and HUD drawing on the same fixed combat trajectory, independently of host timing.

#### Scenario: A hit overlaps time effects
- **WHEN** a strike lands during global slowdown and a local time field
- **THEN** the full effect SHALL visibly affect the world pixels in the back buffer and the disabled frame SHALL be invariant to a stale pulse age
- **AND** disabling the pulse SHALL preserve the HUD hit cue and combat trace
- **AND** the probe SHALL NOT swap the stimulating back buffer

#### Scenario: Local photosensitivity analysis
- **WHEN** a local FFmpeg with the photosensitivity filter is available
- **THEN** the two contiguous sequences SHALL be analyzed separately, with complete metadata required for every frame
- **AND** missing tooling SHALL be reported as unavailable and measured results SHALL NOT be interpreted as compliance
