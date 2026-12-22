## Context

The locked host creates a compatibility context and reports logical window dimensions. Photographic resolution and mouse positions consequently use different units on a high-density desktop.

## Goals / Non-Goals

Avoid offscreen windows, undersampled framebuffers and filtering that blurs line ink. Keep explicit manual resizing. Do not change display mode, system settings or private GUI sources.

## Decisions

- Use the actual work area to choose a centred initial client size. Query the window surface on resize and scale changes.
- Set the physical viewport after GUI frame setup. Size render targets and captures to match it. Keep normalized hit tests in logical space.
- Reuse the sky, wetness grid and programs on resize. Reduce the filter footprint at fine edges.

## Risks / Trade-offs

More pixels increase GPU cost. Input systems and graphics APIs may report different units on other desktops. Report measured dimensions and platform gaps.
