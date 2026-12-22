## Why

Large material textures delay the first model preview. The editor already avoids reloading unchanged textures, so the remaining wait needs a separate first-decode measurement.

## What Changes

- Measure container inflation and row reconstruction separately for two local inputs.
- Keep only a single verified optimization in the more expensive stage.

## Capabilities

### New Capabilities

- `png-material-load-time` covers byte-preserving first-load performance for material textures.

### Modified Capabilities

None.

## Impact

No new decoder, public signature, external dependency or file format. Local texture files and instrumented copies stay outside the source tree.
