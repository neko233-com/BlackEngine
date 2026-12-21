## Context

Reuse existing state, costs, layout, portrait textures and event semantics.

## Goals / Non-Goals

Native input and hardware-backed window rendering on macOS with a reproducible smoke test. No separate UI host, web view, installer or changes to the template entry.

## Decisions

Compile the sample from its own manifest. Prebake a background and faces in the example build directory. Upload textures once per window and draw cards as transformed GPU quads. Use the same event adapter for host and synthetic input. Capture the backbuffer before swapping via the public GUI API.

## Risks / Trade-offs

Window-system input and injected input are distinct levels of evidence. Report them separately. The application requires a live native graphics context.
