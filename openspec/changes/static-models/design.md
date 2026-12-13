## Context

Author GLB nodes in Editor. No runtime execution of authored files.

## Decisions

Load bounded GLB 2.0 geometry in pure Wang, identify each mesh and preserve references on guarded edits. Separate parsing from platform drawing. Caller owns checked buffers for synchronous submission. Cache per document rather than decoding per frame.

## Risks / Trade-offs

Geometry and color only. Not a replacement for full player material and behavior preview. Windows only.
