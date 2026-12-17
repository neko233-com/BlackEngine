## Why

Primitive-only geometry cannot represent real art. Compiling authored vertices as code also increases startup memory, build latency and opportunities for divergence from streamed data.

## What Changes

Allow geometry from GLB 2.0 assets alongside primitives. Cook it to the existing BE2 layout, ship exact binary data, track it for incremental publishing and verify native GPU results without web or runtime parsing on native targets.

## Capabilities

### New Capabilities

- `static-models`: offline model import, embedded BE2 and hot swap.

## Impact

Scene authoring, offline toolchain, graph cache and all platform builders and hosts. No new executable updates or network channels.
