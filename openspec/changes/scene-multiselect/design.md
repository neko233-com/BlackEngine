## Context
The flat scene format has stable decimal IDs and no parent transforms. The document tracks at most 49 versions. Selection and view preferences are not project data.
## Decisions
Use stable string IDs (including zero), active and anchor identities, and ranges over the filtered Hierarchy order. Compile membership and mixed fields on selection/document changes, not on every draw. Use one validated document change per batch, preserving unrelated source spans. Draw selected outlines with the active member's tool handle; transform from snapshots around individual pivots, not a synthetic parent. Share group visibility with the existing persistent and temporary masks. Windows mouse modifiers come from current keyboard state rather than the previous key message.
## Non-goals
No inferred parenting from actor slots. A group pivot, freehand rectangle selection and nested hierarchies need separate work. Scene picking remains depth tested.
## Ownership
Lead: workspace, selection, docs and validation. Document lane: source and batch tests. Renderer lane: geometry and visibility with GPU probe. Interaction lane: disposable HWND test.
