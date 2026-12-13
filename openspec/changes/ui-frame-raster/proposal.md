## Why

Headless logic checks do not show overlapping controls, clipping or text placement in a frame.

## What Changes

Rasterize the recorded Editor GUI primitives at the original canvas size to a PNG, without opening an Editor or using desktop input. Identify this output as a software replay, not GPU capture.

## Capabilities

### New Capabilities

- `ui-frame-raster`: offline inspection of the Editor UI command stream.

## Impact

Windows-only development tool. No new package, application dependency, project changes or installed fonts.
