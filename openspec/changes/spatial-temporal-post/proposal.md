## Why

Native scenes need an optional filter that can smooth local noise and use prior frames without dragging silhouettes across disocclusions. A small deterministic pixel reference also makes regressions in motion direction, depth comparison and history ownership observable without a window.

## What Changes

- Introduce an independent Wang package with a GLSL 1.20 fragment shader and a matching CPU sample evaluator.
- Track history continuity explicitly through successful frame commits, resize, camera changes, cuts and skips.
- Document the signed velocity convention, sampler state, depth storage, bypass and host responsibilities.
- Accept linear highlights and an optional projected depth for a moving surface. Offer a separate spatial edge pass for an opaque, tone-mapped image.

## Capabilities

### New Capabilities

- `spatial-temporal-post` provides depth-aware spatial filtering and temporal reprojection.

## Impact

The standalone package owns the shaders, CPU reference and history state. Tidal Garden exercises floating-point resolve and motion inputs. Model Studio exercises edge smoothing. These hosts own their resources, shader compilation, readback and timing.
