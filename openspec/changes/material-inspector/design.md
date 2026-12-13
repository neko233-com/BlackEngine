## Context
Renderer fields are optional in be.scene/1. ID 1 has special defaults. Layer indices refer to the texture array in the project's default graph, not the Project directory enumeration.

## Goals / Non-Goals
Expose the existing renderer contract. No arbitrary shader editing, editing of graph paths or new dependencies in Player.

## Decisions
Resolve bounded inputs on open and on explicit layer actions, never in each draw. Recheck catalog on commit, reject a changed mapping. Derive mixed flags on selection/scene changes. Reuse native searchable picker, existing transaction history and scene storage. Exclude tooling-only sprites and transforms without a renderer. No project script execution.

## Risks / Trade-offs
The catalog can reject unusual graphs; do not manufacture missing layers. The authoritative cooker still validates texture content and alternate groups. Preview and cooked output are different evidence.
