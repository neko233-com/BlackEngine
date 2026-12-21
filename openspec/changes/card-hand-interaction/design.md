## Context

The sample is a Wang software renderer with text scene input. Existing poses do not have persistent interaction state.

## Goals / Non-Goals

Support a small stable hand, pointer capture, target preview and atomic play. No window backend, Steam dependency, deck draw system or full combat loop.

## Decisions

Keep logical 360 by 640 coordinates and integer card transforms. Hit testing and drawing use one inverse transform and rounded mask. A scene-order ID never changes during play. Accept ordered pointer events, allow one played card per lane and debit energy only at commit. Cache the 3D sky and each face once. Reuse the destination for consecutive 720 by 1280 shots.

The template entry accepts `--hand` and a sequence of pointer events. Its optional `--classic` comparison uses the existing 3D card shader. The illustrated path decodes a bounded 2 by 2 RGBA8 PNG atlas, samples inside each quadrant and paints the title, gilded frame and numeric badges separately. Both paths use a flat UI layer over the same sky.

## Risks / Trade-offs

The preview uses a fixed portrait aspect and isolated card layers. Hosts must map input into the logical viewport. The legacy renderer has outstanding ownership diagnostics separate from new rules.
