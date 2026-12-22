## Why

Projects can submit particle bursts, but the spawn, initialization, motion and output parameters are embedded in scripts. Artists and tools need a bounded graph document that can be revised without touching a live instance on failure.

## What Changes

- Add a Wang package for named event graphs, validated numeric edits and deterministic emission.
- Retain VFX1 event ordering and capacity rules, and emit reusable billboard data for existing renderers.
- Include focused replay tests and a headless example.

## Capabilities

### New Capabilities
- `vfx-graph-runtime` — compile and play event-driven particle graphs.

## Impact

The optional BlackEngine-VFXGraph package consumes the existing VFX1 implementation. The implementation moves inside packages/vfx so local package graphs can resolve it. The engine still exposes the original eight functions. Editor replay, player staging and reference probes follow the new canonical path. Real-time host integration, GPU simulation, custom shaders and GUI editing are separate.
