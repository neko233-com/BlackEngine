## Context
Existing meshes require rgb and ID 1 supplies legacy styling. Transform-only nodes do not accept renderer data.
## Goals / Non-Goals
Keep mesh, hierarchy and unrelated fields. Never edit asset files. No generalized new component model.
## Decisions
The sole detached form is material:false with no rgb/layer/spin/tint. Decode to neutral white, no layer/tint/spin. Add writes explicit neutral defaults. Reuse the scene transaction, external revision checks and selection history. Suppress edits on empty or locked targets. For mixed membership add to missing meshes only.
## Risks / Trade-offs
Requires the updated engine reader; old tools reject the marker. Verify persistence and cooking separately.
