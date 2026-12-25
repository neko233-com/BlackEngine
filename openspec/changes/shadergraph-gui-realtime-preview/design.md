## Decisions

`GuiState` is a reference class whose mutating methods use `self` to satisfy strict single-owner checks. Every document edit goes through `EditorDocument.Open` before commit, pushes a bounded 32-entry undo stack, and recomputes the CPU preview hash. Viewport pan/zoom intentionally do not alter the document or shader hash.

The Web editor compiles every graph change through `editor-server.mjs` invoking `cli/Main.wang` or `cli/Pbr.wang` from the current Wang Release compiler, so GPU preview WGSL matches engine emission exactly. Fragment preview attaches a fullscreen-triangle `@vertex` entry to the fragment-only module; PBR preview renders the real `vertex_main` + four `[[color(0..3)]]` G-buffer attachments.

## Risks / Trade-offs

The browser editor is a local development host (loopback compile endpoint) and does not execute arbitrary remote code. PBR preview uses a fixed fullscreen triangle and constant G-buffer slots; project texture bindings and interactive 3D material viewport are follow-ups.
