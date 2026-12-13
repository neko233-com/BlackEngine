## Context
be.scene/1 currently requires rgb on geometric nodes; layer, spin and tint default specially for ID 1.

## Goals / Non-Goals
Preserve mesh, actor, transform and hierarchy. Do not create a new runtime material or change omitted-marker semantics.

## Decisions
Own tools/read-scene.ps1, tools/test-removed-scene-material.ps1 and the material contract notes. Check field presence with Contains, not truthiness, before normalizing. The marker survives in the processed record. Only the transient read model receives neutral renderer values.

## Risks / Trade-offs
Old readers reject the marker. Validate both primitive and GLB outputs against explicitly authored neutral scenes. Reject mixed authoring and check the last-good output remains intact.
