## Context
The Wang emitter is authoritative. Hosts own GPU objects and present a clip-space stream. Missing settings must leave projects without a VFX dependency.

## Goals / Non-Goals
Reproduce the Windows gameplay effect contract on mobile with real GPU depth and alpha. Not a generic graph editor, runtime JSON loader, or WebGPU feature.

## Decisions
- Opt in from native geometry staging only. Generated AOT wrappers are identical to Windows. Gameplay DLL generation and Web code remain separate.
- Reuse the Windows projection and stable world ordering. Native handles own presentation state per player. Process only consumed sprite frames; do not multiply the published sprite clock by speed twice. Preserve simulation on graphics recreation.
- Root owns staging, packaging, shared projection/ABI, native bridge tests and docs. Android owns game/activity/GLES, Windows agent owns the MuMu probe, Apple agent owns Swift/Metal and export test.
- Keep diagnostics out of production operation. Use unique test packages, no overwrite, uninstall only the test IDs after checking identity.

## Risks / Trade-offs
AOT list allocation and buffer uploads are bounded, not zero-cost. Apple source and host-ABI tests are not Metal device evidence. Check both clipping conventions and restore GPU state.
