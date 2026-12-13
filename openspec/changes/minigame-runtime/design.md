## Context
A mini-game VM exposes wx or tt and global frame callbacks, not browser UI. The ABI is defined in docs/interface-lock.md §4.55–4.56. The host consumes a generated gameplay module, not a second implementation of the simulation.

## Goals / Non-Goals
Support single-player Demo2D with one 512 × 512 atlas and local cues. No dynamic loading, DOM adapter, remote updates, 3D or particle passes. A platform simulator, packaged-host smoke and actual device validation are separate evidence.

## Decisions
- The entry awaits start(api, module, config), which owns one session. Stats snapshots allow game-state probes without polling the heap after a subsequent ABI call. Close is idempotent.
- Render a preallocated instanced WebGPU batch in Wang order. Use the design aspect ratio, a device-size backing buffer and one letterbox transform shared with touch input. Preserve tile borders, negative-width flip, tint, straight alpha and pixel-space rotation.
- Use 60 Hz time accumulation capped at eight ticks. Latch upgrade and reset gestures for exactly one tick. Hidden state clears input, timing and active audio.
- Test the actual generated package in a CommonJS environment without DOM or Node globals. Keep negative host tests separate from simulation evidence. An optional headless GPU test exercises WebGPU pixels.

## Risks / Trade-offs
Local audio support and graphics drivers vary by device. Device loss or invalid assets fail explicitly rather than silently switching hosts. Platform IDE builds, device previews and releases need separate credentials and hardware.
