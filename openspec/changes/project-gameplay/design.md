## Context

Opening an untrusted document must not run the game. Slot positions are determined by project code, not scene JSON.

## Decisions

Show each slot in a deterministic, labelled exploded layout with depth-tested primitive and GLB geometry. Never save display offsets. Use src/gameplay.wang presence for project mode. Let the trusted engine launch Play and Live only on deliberate user input. Replay remains a separate software demonstration.

## Risks / Trade-offs

The overview does not predict authored spawn positions or runtime visibility. Require saved settings and main scene before project launches.
