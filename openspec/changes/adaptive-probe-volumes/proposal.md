## Why

Three-dimensional scenes need a reusable, authored lighting volume for surfaces and moving objects. The engine's existing DynamicGi module operates on a 2D grid.

## What Changes

- Add an independent Wang package with bounded adaptive probe placement and two lighting scenarios.
- Accept explicit point sources, axis-aligned occluders and diffuse reflectors from code or JSON.
- Test visible-corner interpolation, budget handling and publication of complete volumes.

## Capabilities

### New Capabilities

- `adaptive-probe-volumes` defines the CPU volume editor, bake and runtime query contract.

## Impact

Only the optional package is needed for CPU sampling. A renderer chooses when to apply the returned linear light.
