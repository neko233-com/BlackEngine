## Context

Projects can already load orthogonal Tiled layers and draw to the engine framebuffer. An optional gameplay module should consume their integer data without pulling the tools into a game.

## Goals / Non-Goals

Provide deterministic room ancestry, a single useful lock and key, collision and four-neighbour paths in a bounded grid. Avoid runtime randomness and per-step path recomputation. General graph authoring, weighted paths, multi-key puzzles and rendering APIs stay outside the base package.

## Decisions

- Grow a tree over neighbouring room slots with a local integer PRNG. Reserve margins for corridors. The lock cuts the incoming corridor of a deepest leaf. Select a key chamber outside the exit branch when available.
- Import integer GIDs from a rectangular layer by value. Reject damaged borders, ambiguous markers and unsupported tiles. Manual layers have no generated room tree.
- Check actual cells using two flood fills, first with the door locked and then unlocked. Share the traversal rules with path and movement. Use deterministic cardinal ordering and no wall-clock input.
- Publish a usable map only after checks. Keep HD rendering and any engine imports in the example.
- Use the same input method for real GUI events and logical replays. A checkpoint records up to 4096 successful moves in the current floor, the floor number and map digest. Validate and replay a candidate on a fresh player before replacing state. The previous slot survives a failed save or restore.
- Reuse Atlas geometry for the retained HD background texture, rebuilding only on a floor or key change. Animate the compass and trail independently of the logical grid.

## Risks / Trade-offs

Room slots constrain possible shapes. A single-cell avatar and narrow corridors suit grid-based movement. Larger agents require a separate clearance model. Path queries have a bounded but nonzero allocation cost and should be reused between decisions.
