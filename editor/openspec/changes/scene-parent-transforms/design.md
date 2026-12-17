## Context
be.scene/1 supports translation, positive three-component scale and Y yaw. BE2 bakes meshes. Preserve untouched flat documents.
## Goals / Non-Goals
Support contiguous subtrees and preserve world poses. No arbitrary matrices, inherited game logic, skeletal animation or new runtime parenting API.
## Decisions
Optional parent is a prior integer ID in the current ancestor stack (zero valid); null or absent is root. Limit to 32 edges and existing world/local ranges. Forbid spin (default true for ID 1), cross-actor edges and unequal parent X/Z scales to avoid shear. Compose T + Ry * S * local T (+X rotates towards -Z), multiply scales and add yaw. Apply slot offsets once, after resolving. Reparent one subtree by inverse parent pose. Keep Inspector local; avoid writing display coordinates. Reject ambiguous edits atomically.
## Risks / Trade-offs
A parent with nonuniform horizontal scale cannot represent all descendant yaw transforms. Refuse the operation, never approximate shear. Keep unsupported clipboard operations explicit. Editor and engine must upgrade together for new documents.
