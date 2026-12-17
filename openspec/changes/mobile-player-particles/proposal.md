## Why
Windows gameplay already renders VFX1 bursts. Mobile builds currently ignore the same project asset, so effects disappear when switching targets.

## What Changes
- Bake the existing validated configuration into native Android and Apple gameplay targets.
- Share the Wang simulation and native projection, with GLES and Metal instanced passes.
- Verify actual Android GPU readbacks separately from iOS export and Apple device checks.

## Capabilities
### New Capabilities
- `mobile-player-particles`: Optional mobile VFX1 integration.

## Impact
Gameplay staging, native host generation, Android packaging, Apple export and platform verification. No new player network or save protocol.
