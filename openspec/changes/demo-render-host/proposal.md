## Why

The independent 2D and 3D examples cannot run with the current Wang parser. Their small regression frames are insufficient for art review.

## What Changes

- Migrate both demos to strict Wang, correct RGB PNG output and compare an authored presentation to a compact baseline from the same gameplay.
- Keep both demos independent of the engine renderer.

## Capabilities

### New Capabilities
- `demo-render-host` measures reproducible local renders from the standalone demos.

### Modified Capabilities

## Impact

Only the adjacent BlackEngine-Demo2D and BlackEngine-Demo3D source, tests and instructions change. No engine API changes.
