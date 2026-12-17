## Context
Sprite tint multiplies the atlas and cannot turn black pixels white.
## Goals / Non-Goals
Reflect damage, not proximity. Do not change HP, RNG, cooldowns, scoring, enemy removal or draw budget.
## Decisions
Use silhouette masks at slots 80..82 for 5..7 in both themes (binding). Carry six simulation ticks on living enemies, keep bounded visual copies for lethal hits. The standalone demo owns its own specification. Root integrates the pinned project adapter and checks source hashes. A separate WGL test (prefab) reads actual pixels.
## Risks / Trade-offs
Replacement atlases must reserve the same masks. Modified state needs fresh snapshots.
