## Why

Window screenshots are limited by the display. The hand sample needs native-resolution portrait frames for export.

## What Changes

Add an explicit offscreen capture pass in the standalone HandWindow example with a Wang RGBA8 PNG writer and a hardware test.

## Capabilities

### New Capabilities

- `card-gpu-capture` renders into a separate framebuffer on a live GUI context.

## Impact

Only HandWindow's UhdCapture module, isolated tests and the sample's explicit capture invocation. No dependency or window backend changes.
