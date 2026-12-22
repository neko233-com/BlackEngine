## Why

A hard-coded 1920 by 1080 client area can exceed the visible desktop. Rendering with one pixel per window point loses detail on dense displays.

## What Changes

- Fit character and stress-test windows to the usable desktop and measure the actual drawable.
- Render the scene, dialogue and HUD at the measured pixel dimensions. Retain input coordinates in logical window space.

## Capabilities

### New Capabilities
- `native-display-fitting` — desktop sizing and high-density rendering.

## Impact

Shared desktop display helper, the two character scenes and proof readbacks. The locked GUI package remains unchanged.
