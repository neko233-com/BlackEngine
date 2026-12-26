## ADDED Requirements

### Requirement: Optional dependency-free pure Wang package
The `BlackEngine-XR` package SHALL be an optional `0.1.0` pure Wang package with entry `src/Lib.wang`, no package dependencies, `@Version("1")` after imports, no top-level `var`, no FFI, no native platform code, no wall clock or randomness, and SHALL pass `wang check --ownership` on all four Wang source/test files.

#### Scenario: Strict ownership check
- **WHEN** `wang check <file> --ownership` runs on `src/Lib.wang`, `src/PlatformBridge.wang`, `tests/Lib.test.wang` and `tests/PlatformBridge.test.wang`
- **THEN** each reports `ownership: ok (single-owner model)` and exits 0

### Requirement: Q16 deterministic types and session state machine
The core SHALL provide `Vec3Q16`, `QuatQ16`, `PoseQ16`, `PlaneQ16`, `Anchor`, `ControllerState`, `ViewEye`, `FeatureCaps` and `HitResult`, plus `Session` states `SESSION_IDLE/STARTING/RUNNING/PAUSED/STOPPED` with `Start`, `StartWithCaps`, `Pause`, `Resume`, `Stop`, `Step(session, dt_ticks)`, `StateName` and `LastError`. `Step` SHALL be the sole time source and SHALL smooth tracking confidence in Q16 and expire planes and anchors deterministically.

#### Scenario: State cycle and fixed-tick update
- **WHEN** a session starts, advances `START_TICKS`, pauses, resumes and stops
- **THEN** states progress `idle -> starting -> running -> paused -> running -> stopped`, tick freezes while paused and identical step sequences produce identical `Snapshot` and `FrameHash`

#### Scenario: Timeline reaches its wire limit
- **WHEN** a start, step or plane or anchor expiry would exceed the timeline's largest serialized tick
- **THEN** the operation returns an explicit error before changing tracking state. A step that ends exactly at the limit still expires its objects. Serialized counters saturate at the limit so the final snapshot remains readable.

#### Scenario: Snapshot state and timeline disagree
- **WHEN** startup has already reached its deadline, tracking starts before the recorded deadline, or a non-tracking snapshot contains tracked objects
- **THEN** restore reports an explicit error and preserves the live session's state and tracks.

### Requirement: Explicit capability gating without fallback
Every capability-dependent operation SHALL check `FeatureCaps`; requesting a capability absent from `FeatureCaps` SHALL return `false` (or an empty result / `Hit=false`) with `LastError` equal to `platform: feature <name> not available`, with no silent fallback. `Start(session)` SHALL use only explicit CPU-only default capabilities without auto-detecting devices.

#### Scenario: Missing capability rejection
- **WHEN** `RequestFeature`, `AddPlane`, `AddAnchor`, `SetController` or `EyeViews` is called on a default-capability running session for a device feature
- **THEN** it fails with `platform: feature <name> not available`

### Requirement: Stable hit testing, stereo views and snapshot round-trip
`HitTest(session, rayOrigin, rayDir) -> HitResult` SHALL intersect a ray with axis-aligned finite plane bounds, choose nearest distance with lexicographic Id tie-break and keep planes/anchors/controllers in Id order. `EyeViews(session, ipd_q16, width, height)` SHALL return deterministic symmetric left/center/right `ViewEye` entries. `Snapshot` and `Restore` SHALL round-trip full session state exactly.

#### Scenario: Hit ordering and bounds
- **WHEN** two overlapping planes are hit at equal distance or a ray passes outside finite bounds
- **THEN** the smallest Id wins the tie and out-of-bounds rays miss

#### Scenario: Fixed-point range checks
- **WHEN** a pose coordinate is outside the Q16 bounds or a nearly parallel ray would intersect beyond every permitted plane extent
- **THEN** the pose is rejected and the ray misses without overflowing fixed-point calculations

#### Scenario: Symmetric stereo
- **WHEN** `EyeViews` is called on a running stereo session with rotated head pose
- **THEN** left, center and right positions satisfy `left + right == 2 * center` in Q16 and share fov/near/far/aspect/dimensions

### Requirement: Bounded strict JSON envelope contract
`PlatformBridge.wang` SHALL expose `CapsFromJson`, `CapsToJson`, `DecodeFrame(session)` and `EncodeFrame(session)`, plus `CheckEnvelope(text) -> string` returning `""` for a valid `xr/1` envelope or an explicit reason otherwise. It SHALL bound input size/depth/tokens, reject duplicate/unknown/missing fields, floats, out-of-range integers, unsorted ids and invalid pose/plane semantics, and apply decoded frames atomically without exceptions or partial state.

#### Scenario: Valid and invalid envelopes
- **WHEN** `EncodeFrame` output is passed to `CheckEnvelope` and `DecodeFrame`
- **THEN** validation returns `""` and the target session reproduces the encoded frame; malformed, oversized, duplicate-key, float, unsorted-id and unsupported-format envelopes return explicit reasons and leave session state unchanged

#### Scenario: Incompatible tracking updates
- **WHEN** a frame contains an expired track, includes data without a declared or local capability, or is submitted to snapshot restore
- **THEN** the operation reports an explicit error and preserves the tick, pose, confidence and tracked objects

### Requirement: Headless verification and explicit unverified hardware targets
The change SHALL provide `tools/test-xr.ps1` emitting one-line JSON with non-zero exit on failure, and `docs/xr.md` documenting architecture, optional status and explicitly unverified hardware targets ARKit, ARCore, WebXR and visionOS.

#### Scenario: Headless gate
- **WHEN** `pwsh -NoProfile -File ./tools/test-xr.ps1` runs
- **THEN** 4 ownership checks and 17 VM + 17 native tests pass and a single `ok:true` JSON object is printed

#### Scenario: Unverified status disclosure
- **WHEN** a reader checks platform claims in `docs/xr.md`
- **THEN** ARKit, ARCore, WebXR, visionOS devices, FFI bridges and hardware readback are explicitly listed as unverified or not implemented
