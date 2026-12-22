## Why

Demo3D provides deterministic pickup logic and a cel renderer but has no realtime player controls. Test combat timing in a standalone native player without changing existing projects or template pins.

## What Changes

Add an HD sword duel with fixed-step movement, dodge, telegraphed enemy strikes, hit stop, global slow time, local enemy dilation and an optional monochrome hit response. Keep timing records for the actual window.

## Capabilities

### New Capabilities
- `chrono-arena` covers desktop combat timing and presentation.

## Impact

The sample consumes engine code, the existing Demo3D math and toon shading, and the pinned GUI package. No change to existing engine signatures, project manifests or player packages.
