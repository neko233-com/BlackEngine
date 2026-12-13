## 1. Navigation and projection
- [x] Add natural, telephoto and classic focal length calculation and guard interactive changes.
- [x] Apply grid and label visibility independently, including label hit regions.

## 2. Evidence
- [x] Add aspect-ratio, pivot and switching tests and extend the existing WGL probe.
- [x] Run the perspective WGL probe and inspect native readback results.
- [x] Run both Wang test backends and strict OpenSpec validation as part of the editor batch.

### Windows x64 · 2026-12-13

`pwsh -NoProfile -File tests/perspective.ps1` passed on NVIDIA GeForce RTX 5070 Ti, using native AOT without plugins. The run produced 25 frames, `frames.sha256` and `perspective.log` in local `build/perspective-43ca2eb5248140e2b49c33f25e63fbe8/`.

- In the 680 × 136 dock, the same off-axis marker projected to (698,113) with Classic, (572,113) with Natural and (564,113) with Telephoto. All three ID picks matched the marker. Independently sampled shaded widths decreased in that order. The probe also checked rectangle selection, stale-hit rejection and independent grid and label hiding.
- Existing classic checks passed: near/far widths 140/62 px, wall 680 px, 1,767 grid samples. The probe covered near/far clipping, scissor, GLB occlusion, offset drag and cancel, orbit, fixed-eye look, forward motion, and return to orthographic projection. This was the standalone WGL probe, not an installed editor UI session.
