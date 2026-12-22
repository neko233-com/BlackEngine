## Context

VfxHelper already validates event timing, orders simultaneous events, expires particles before admission, and hashes the committed state. VfxRender consumes seven scalars per billboard. A graph should preserve both boundaries.

## Goals / Non-Goals

Provide a bounded authoring document, stable node identifiers, event routes, staged reload and reproducible rendering data in Wang. No GUI dependency, uploaded kernel, script execution or time-dependent simulation.

## Decisions

- Each event follows a typed, non-branching route. Different events can share downstream contexts. Compile node links once and reject cycles, unreachable nodes, unknown fields and unsupported ranges.
- Pack the stable event node identifier into the existing sequence space. Preserve order by external sequence then event ID. The graph controls the fixed-point trajectory, diameter and color ramp. Presentation alpha has no authority over simulation.
- Keep current graph, queued and live bursts and prepared stream on failure. A successful replacement starts a fresh timeline. Numeric edits return a validated new source document.
- Expose an explicit retained stream compatible with VfxRender. The host chooses the camera or canvas anchor, clipping and actual draw.
- Keep VFX1 in a single package-owned module. The old engine module delegates the eight functions directly. A nested manifest under src/particles would also claim the renderer and invalidate its core imports, so the emitter imports the implementation by its engine-relative path. Keep this exact hierarchy in player, reference and editor stages. Consumers naming VfxHelper or VfxBurst import the canonical module because Wang prohibits public imports.

## Risks / Trade-offs

The first version supports small CPU events with finite lifetimes. Its output contract does not prove GPU execution. Data reload resets the tick on success. Applications that need ongoing bursts can keep the old instance alive until they expire.
