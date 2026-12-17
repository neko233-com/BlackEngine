## Why

One texture restricted to entity 1 prevents real multi-material rendering. Give every node an independently authored material binding without changing the hot path to one draw per entity.

## What Changes

Add a bounded RGBA texture array, per-node layer/spin/tint bindings, incremental dependencies and signed swaps on the existing BE2+BE3 transport.

## Capabilities

### New Capabilities

- `material-layers`: textured nodes in the same draw with cross-resource validation.

## Impact

Wang scene and geometry, cook and publish, Windows WGL, Android GLES, Apple Metal and WebGPU hosts. No code download.
