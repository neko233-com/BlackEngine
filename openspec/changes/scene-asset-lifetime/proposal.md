## Why

WAL1 resolves imported catalog IDs but clearing an index does not retire a
player's loaded data. Overlapping scenes need a common lifetime for the same
object, including when the next scene fails to load.

## What Changes

- Add synchronous scene ownership for selected WAL1 IDs in the asset library.
- Exercise replacement, additive ownership and rollback with both recording
  callbacks and a small imported PNG/WAV example.

## Capabilities

### New Capabilities
- `scene-asset-lifetime` manages resident resources across named scene slots.

## Impact

Opt-in Wang module in packages/asset-library. Existing indices, GUID resolution,
package locks, player selection and import formats stay unchanged.
