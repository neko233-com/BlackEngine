## Context
Scene text is authoritative. Display slots, inherited world poses and runtime motion are not local values.

## Goals / Non-Goals
Copy local Transform, one transform property or material RGB. Reset or paste the same typed value into the entire selection. Not a new component system, OS clipboard or asset material override.

## Decisions
Use the existing native search popup, independent of the hierarchy clipboard and project toolbar. Capture the active node, not a mixed value. Validate the complete candidate scene, then use project.change once and rebuild selection caches. Close on external reindex. Save remains explicit.

## Risks / Trade-offs
A parent and its child both receive local values when both are selected. Reject invalid resulting world transforms atomically. Preserve original spelling when equivalent. 2D tool nodes are not sprite gameplay data.
