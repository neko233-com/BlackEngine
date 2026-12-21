## Why

The engine hub hardcodes a compact regression size for its main demo. A 4K capture through the old path would construct large channel lists, depth buffers and per-byte hex strings.

## What Changes

- Default the hub demo to HD and support named display sizes, orientation, scaling and an explicit pixel-art canvas.
- Resolve output budgets before allocating, project perspective scanline bands in the full camera space, and publish a packed PNG.
- Preserve bench and shots as compact regression modes.

## Capabilities

### New Capabilities
- `hd-display-profile` covers display planning and bounded software capture.

### Modified Capabilities

## Impact

Engine entry, DisplayProfile, DisplayCapture, Pipeline and focused tests. The game player, device presets and editor remain separate.
