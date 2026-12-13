## Context
The editor and engine already check preorder ancestry, 32 edges, actor binding, spin, equal parent X/Z scale, and local/world ranges. The object clipboard is session-only.
## Goals / Non-Goals
Keep transforms and descendant naming predictable for artists. Do not exchange application objects through the OS clipboard or parse external text as game objects.
## Decisions
Capture validated rows and world poses at copy time. Cut references the current revision only. Treat each maximal selected subtree as a contiguous preorder interval. Copy allocates IDs after both destination and snapshot IDs, remaps internal parent links, keeps descendant names, handles legacy ID 1 defaults, and selects new roots. Plain copy/paste keeps world pose beside the active anchor or at root when no anchor. Plain cut/paste remains sibling reorder. Ctrl+Shift+V pastes under the active object keeping locals; menu alternative keeps world. Retain both source and current geometry until candidate validation. Duplicate and Delete cover unselected descendants.
## Risks / Trade-offs
A hidden subtree can be deleted, so undo restores exact source and selection. A pasted pose may exceed local limits or introduce shear; reject rather than clamp. Siblings are independent of parent names. Snapshots do not embed external GLB bytes; model validation still runs before commit.
