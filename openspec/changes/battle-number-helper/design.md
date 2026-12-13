## Context
The reference BattleNumberHelper forwards anchored structured requests; its style and multi-hit implementations control motion. Wang projects have their own tick and batch.
## Goals / Non-Goals
Map that behavior to 2D world anchors. No Unity dependency, global canvas, rich text or new game rules.
## Decisions
Use per-session pools, stable numeric unit IDs, explicit segment and critical flags. Glyphs 83/84 represent signs. The component owns bounded slots, priority and offsets (binding); helper, numeric validation and project event path belong to root. Capture UID at the point of damage before removal without changing the existing event triple. Never mistake a high damage value for an explicit critical.
## Risks / Trade-offs
The local implementation does not cover every animation or custom Unity controller. Keep the old script entry available.
