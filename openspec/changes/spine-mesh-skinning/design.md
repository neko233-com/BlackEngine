## Context
Preview bone-weighted meshes on World and Canvas.
## Goals / Non-Goals
Use ordered textured triangles and regions. No project code execution, player integration or free-form deformation.
## Decisions
Editor lane owns rig_preview and rig_stage. QA lane owns tests/rig_ui.ps1 and tests/damage_ui.wang rig probes.
Use spine.surfaces_into and gui.projective_triangle. Fit setup bounds to actual points. Keep UVs local to the atlas rectangle. Preserve paused time, current controls and texture cleanup.
## Risks / Trade-offs
Reject unsupported assets explicitly. No change to existing project files.
