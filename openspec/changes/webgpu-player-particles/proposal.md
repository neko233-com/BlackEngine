## Why
The WebGPU gameplay build should not drop configured gameplay effects or duplicate Wang simulation in JavaScript.

## What Changes
- Compile the same VFX1 entrypoints into the web-only gameplay module.
- Package a conditional WebGPU pass and verify parity on real GPU frames.

## Capabilities
### New Capabilities
- `webgpu-player-particles`: World and Canvas effects on WebGPU HTML.

## Impact
Web gameplay staging, renderer and development profile. Native targets remain native.
