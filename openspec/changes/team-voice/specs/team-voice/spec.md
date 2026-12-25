## ADDED Requirements

### Requirement: Pure Wang AOT-ready voice core
The `blackengine-teamvoice` package SHALL be pure Wang with entry `src/Lib.wang`, no third-party dependencies, no `const`/`match`/`enum`/`trait`/`null`/bitwise operators/`try/catch`/top-level `var`/if-expressions, `@Version("1")` after imports, and SHALL pass `wang check --ownership` on every source and test file.

#### Scenario: Strict ownership check
- **WHEN** `wang check <file> --ownership` runs on any `.wang` file under `../BlackEngine-TeamVoice`
- **THEN** it reports `ownership: ok` and exits 0

#### Scenario: Native AOT harness
- **WHEN** `tests/Harness.wang` is built with `build-bin --backend native --no-plugins` and run alongside `wang run`
- **THEN** both emit the same deterministic one-line status and digest

### Requirement: Deterministic session state machine and membership
The core SHALL provide a deterministic `Session` state machine `idle -> joining -> joined -> room <-> muted -> leaving -> idle` driven by `Step(state, dtTicks)` with no wall clock or randomness, plus room membership indexed by stable string IDs in insertion order.

#### Scenario: Join handshake and leave cleanup
- **WHEN** `Join` is called from `idle` and `Step` advances 50 ticks, then `EnterRoom`, `Leave`, and `Step` advances 20 ticks
- **THEN** states progress `joining -> joined -> room -> leaving -> idle`, and leaving clears the room ID, members and jitter ring

#### Scenario: Invalid transition
- **WHEN** `EnterRoom` or `SetMuted` is called while `idle`
- **THEN** it returns false and records `LastError` without changing state

### Requirement: PTT, VOX and priority speaker
The core SHALL support PTT and VOX talk modes with fixed-point VOX amplitude thresholds and hold ticks, mute gating, and a priority speaker flag reflected in outbound frame headers.

#### Scenario: PTT gating
- **WHEN** `SetPtt(true)` is applied in `room` with PTT mode
- **THEN** `IsSpeaking` is true and `BuildOutboundFrame` emits a 336-byte frame with PTT and priority flags when enabled; muting suppresses output

#### Scenario: VOX hold expiry
- **WHEN** `AnalyzeVox` exceeds the enter threshold and `Step` advances past the hold window with silence
- **THEN** `IsSpeaking` transitions from true to false on ticks alone

### Requirement: Fixed PCM frame envelope and fixed-point gain
The core SHALL pack and unpack fixed 336-byte frames (16-byte header plus 320-byte PCM16 mono payload) carrying sequence number, timestamp in ticks, codec, flags and payload length, and SHALL apply int64 Q16 fixed-point gain deterministically with clamping.

#### Scenario: Roundtrip and corruption rejection
- **WHEN** a valid frame is unpacked or magic, version, codec, payload length or total size is corrupted
- **THEN** valid frames preserve all fields and samples, while corrupted inputs return `Valid=false` or empty bytes

#### Scenario: Q16 gain
- **WHEN** gain 32768 is applied to sample 10000
- **THEN** output sample is 5000; negative samples round symmetrically and results stay within int16 range

### Requirement: Bounded jitter buffer and loss/reorder detection
The core SHALL use a bounded preallocated jitter ring with drop-oldest policy, deterministic `Step(state, dtTicks)` playout clock, and sequence-based loss, reorder and duplicate counters.

#### Scenario: Drop-oldest when full
- **WHEN** frames 0..3 arrive at a capacity-3 ring
- **THEN** frame 0 is dropped (`DroppedOldest=1`), depth stays 3, and playout emits 1, 2, 3

#### Scenario: Loss and reorder accounting
- **WHEN** frames 0, 4, 2, 3, 4 arrive in that order
- **THEN** loss gap 3, one reorder and one duplicate are counted, and only accepted frames update member speaking state

### Requirement: Explicit unbound audio bridge result
The core SHALL return `unsupported: platform audio bridge not bound` from `Capture` and `Render` until a host injects an `AudioBridge` descriptor, and SHALL never fabricate microphone samples, speaker output or network audio.

#### Scenario: Unbound capture and render
- **WHEN** `Capture` or `Render` is called on a fresh session
- **THEN** `Supported=false`, `Code=0`, `CapturedFrames=0`, `RenderedFrames=0`, and `Message="unsupported: platform audio bridge not bound"`

#### Scenario: Injected host descriptor
- **WHEN** a ready descriptor with host-owned handles is bound
- **THEN** `Capture`/`Render` report host-owned status (`Code=3`) with zero fabricated frame counts, and `PrepareRender` returns PCM with per-member fixed-point gain applied

### Requirement: Optional macro gate
The core SHALL expose `FEATURE_TEAMVOICE` so `tools/sdk-macros.ps1` (owned by the main lane) can gate inclusion without modifying that script.

#### Scenario: Macro name query
- **WHEN** a consumer reads `FEATURE_TEAMVOICE` or `FeatureMacroName()`
- **THEN** both equal `"FEATURE_TEAMVOICE"`

### Requirement: Headless verification and documented boundaries
The change SHALL provide `tools/test-team-voice.ps1` emitting one-line JSON with non-zero exit on failure, and `docs/team-voice.md` documenting architecture, AOT boundary, host bridge contract, macro usage, App + mini-game notes and unverified real-device status.

#### Scenario: Headless gate
- **WHEN** `pwsh -NoProfile -File ./tools/test-team-voice.ps1` runs
- **THEN** ownership checks, VM tests, native tests and VM/AOT harness parity all pass and a single JSON object with `ok:true` is printed

#### Scenario: Unverified status disclosure
- **WHEN** a reader checks platform and microphone claims in `docs/team-voice.md`
- **THEN** real devices, microphones, OPUS encoding and host bridges are explicitly listed as unverified or not implemented
