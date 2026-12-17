## Context
The current preorder tree has positive scale, yaw and one optional actor slot shared along an edge.
## Goals / Non-Goals
Expose a real grouping transform, never a stand-in mesh. Do not introduce runtime objects or a new BE2 format.
## Decisions
Use mesh "empty" without rgb, meshIndex, layer, tint or spin. Empty ID 1 does not carry implicit material flags. Position the new parent at the active selected sibling's local position with unit scale and zero yaw. A selected descendant contributes only through the highest selected ancestor. Keep actor display offsets separate; only actual renderers can own a slot label. Hide material properties for a selection containing any empty. A selection-only crosshair in Scene must not participate in depth or hit testing. Support creation in a transform-only document; refuse to cook a player with no renderable nodes.
## Risks / Trade-offs
Cross-parent, cross-slot and spinning sets are rejected to avoid unsupported composition. Ancestor bounds and resource limits are checked on the completed document. Name editing is a separate operation, so cancelling rename preserves the group.
