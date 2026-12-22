## Context

A desktop scene has a logical window, a render target and a physical drawable. The software demo describes an HD base without a window.

## Goals / Non-Goals

Use 2× when no override is present. Do not enlarge the OS window, change display settings or override explicit dimensions.

## Decisions

- RenderDensity owns the scale and checks multiplication bounds. The player launch script passes a quality argument only when supplied.
- Keep named software presets at 100 percent unless an explicit percentage is present.
- Limit the blur scratch to a single reusable scan line. Keep the memory ceiling.
- Verify the two repositories from a candidate tree based on the public main branch. Bind the GUI by tag and locked commit, never by an unreviewed checkout.

## Risks / Trade-offs

Doubling both axes quadruples scene pixels. Large or post-processed explicit profiles can still exceed the documented limits. Software ownership diagnostics and native GUI checks are separate.
