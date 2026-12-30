# BlackEngine-XR

Optional, dependency-free, pure Wang XR capability abstraction for future platform bindings. It is NOT a device runtime: no FFI, no native platform code, no sensors, no wall clock, no randomness, no runtime auto-selection and no silent fallback.

- `src/Lib.wang`: Q16 fixed-point deterministic types (`Vec3Q16`, `QuatQ16`, `PoseQ16`, `PlaneQ16`, `Anchor`, `ControllerState`, `ViewEye`, `FeatureCaps`, `HitResult`), `Session` state machine (`idle -> starting -> running <-> paused -> stopped`), fixed-tick `Step`, capability-gated plane/anchor/controller/hit-test/stereo operations, canonical snapshot/restore and deterministic `FrameHash`.
- `src/PlatformBridge.wang`: bounded JSON envelope contract (`xr/1`) for future ARKit / ARCore / WebXR / visionOS hosts: `CapsFromJson`, `CapsToJson`, `DecodeFrame`, `EncodeFrame`, `CheckEnvelope`. Strict validation rejects duplicate/unknown/missing fields, floats, out-of-range Q16 integers, unsorted ids and invalid poses with explicit reasons.
- Missing capabilities return `false` with `platform: feature <name> not available`; no fallback path is invented.
- Frame application checks declared and local capabilities before changing tracking state. Expired planes or anchors are rejected with the current pose, tick and tracks intact. Snapshot restore requires `xr-snapshot/1`.

Headless qualification (no GUI, no device) with the independently verified official Wang 1.0.11 Mac ARM64 compiler, CWANG=0. Strict ownership: zero diagnostics; all 17 existing cases across the two test files passed in each Source, WBC and Native lane (51 executions, no skips, failures or unsupported cases). The canonical import migration changed aliases only, not the XR protocol or behavior. The engine sidecar is a minimum requirement for the planned BlackEngine 0.5.0 release, not a claim of full-engine or future-release qualification.

From this package root, using the exact verified official compiler:

```sh
CWANG=0 wang check . --ownership
CWANG=0 wang test tests --strict -j 1 --result-json
CWANG=0 wang test tests --wbc --strict -j 1 --result-json
CWANG=0 wang test tests --native --strict -j 1
```

Architecture and explicit unverified hardware targets: [docs/xr.md](../../docs/xr.md).
