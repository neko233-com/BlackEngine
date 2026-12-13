## Context
be.scene/1 stores nodes as a flat ordered array. Order controls cooking and actor head selection. Move source spans; never renumber on a move.

## Goals / Non-Goals
Allow single and multiple rows to move together, undo, redo, save, reopen and cook. Clipboard belongs to this editor session and snapshots serialized nodes. Not a parenting or prefab system.

## Decisions
For pointer reorder use document gaps 0...N; preserve internal order. Ctrl+Up/Down moves selected runs one sibling at a time. No filtered reordering. Row captures require a threshold and cancel safely on Escape, loss of capture or invalid target. Ctrl+C/V paste fresh stable IDs after active row, or append on empty selection. Do not touch OS clipboard for objects. Text input, asset browser and console keep priority.

## Risks / Trade-offs
Reject changes while playing or editing another surface. Use existing size limits, checked model validation, atomic scene history, stable visibility and explicit disk save.
