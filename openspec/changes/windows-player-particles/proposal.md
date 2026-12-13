## Why
VFX1 can simulate deterministic bursts and render in a separate preview, but the shipped project player does not submit those particles. Artists need to evaluate world occlusion and Canvas effects inside the same game.

## What Changes
- Bake an optional human-readable emitter into Windows gameplay projects.
- Route Wang tick simulation to instanced OpenGL and D3D12 passes.
- Validate real readbacks, replay and disabled builds.

## Capabilities
### New Capabilities
- `windows-player-particles`: Optional world and Canvas VFX1 player rendering.

## Impact
Windows gameplay staging, project controls, native GPU adapters and tests. No new runtime dependency.
