## Why

BE2 caps a scene at 65536 triangles, blocking large BlackEngine worlds and AAA-scale imports. A 32-bit/chunked successor is needed while keeping the existing BE2 vertex semantics so the WebGPU Player and tooling can load both.

## What Changes

- Define `BEM3`: little-endian magic `BEM3`, version 1, flags (behavior bit), chunkCount, triangleCount, reserved, 21 header f32, optional 99 behavior f32, then chunks of u32 count + count*33 f32.
- Add `src/tools/ConvertBem3.wang` and `cook-scene.ps1 -Bem3` to convert cooked BE2 scenes into BEM3 chunks; validate 1..1048576 triangles and 128 MiB cap.
- Support BEM3 in `web/geometry.mjs`, `web/verify-player.mjs`, `web/player.mjs` and `pack-web.ps1 -BaseScene` while preserving BE2 decoding and validation.
- Verify >65536 triangle decoding and full WebGPU Player runtime loading.

## Capabilities

### New Capabilities

- `bem3-scene-format` defines the chunked 32-bit scene container, conversion path and WebGPU loading contract.

## Impact

BE2 remains supported for existing packages, updates and tests. BEM3 increases the base scene limit to 128 MiB / 1048576 triangles; signed delivery and platform native loaders still need separate adoption.
