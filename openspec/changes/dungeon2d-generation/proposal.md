## Why

Projects need a reproducible map and a playable route from spawn to exit. A painted locked door is insufficient if the key can spawn behind it or a parallel corridor bypasses it.

## What Changes

- Add an optional Wang package for seeded room trees and editable integer tile layers.
- Validate lock progression on actual walkable cells and expose collision, shortest paths and deterministic one-step player movement.
- Provide a headless player example and a separate HD map renderer using the existing engine framebuffer.
- Add an optional playable three-floor expedition in a separate native demo with restart and transactional in-session recovery.

## Impact

The separate demo reuses the existing GUI v0.4.0 tag and commit in its own lock. No changes to engine runtime, project templates, published tags or existing dependency locks. The standalone library has no external dependencies.
