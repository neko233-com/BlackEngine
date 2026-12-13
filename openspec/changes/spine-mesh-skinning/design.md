## Context
Enable bone-skinned atlas meshes alongside region attachments.
## Goals / Non-Goals
Extend the bounded JSON path and add ordered surface sampling. No linked meshes, deform timelines or changes to trusted absolute keyframes.
## Decisions
Loader lane owns parsing, round-trip and load tests; sampling lane owns the batch, pose and mixed tests in the same spine43 package.
Keep the 512 element / 8192 value budgets. Store flat UVs, triangle indices and either XY pairs or packed counts and up to eight influences per vertex. Accept sums within 0.001 of 1. Use slot bone for ordinary vertices, per-influence world matrices otherwise. Reuse MeshPoint storage within each batch item. Keep region-only API strict.
## Risks / Trade-offs
Reject unsupported assets explicitly. No change to existing project files.
