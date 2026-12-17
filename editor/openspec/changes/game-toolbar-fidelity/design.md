## Context
The reference layout has a single Game view below Scene and a distinct control strip. Existing display output is single-target only.

## Goals / Non-Goals
Preserve stable targets, real enabled states and the independent dual-player header. Do not implement imaginary monitor options, a fake debugger or simulated player telemetry.

## Decisions
Reserve space by pane width, not playback state. The left view picker and the right arrow share the existing preview options, while the two triggers have distinct hit IDs. The Scale readout is a lossless multiplier. Preserve full hit heights and fit detents.

## Risks / Trade-offs
Below a full-width dock, omit the redundant left controls before sacrificing the action strip. Existing stopped/playing zoom constraints still differ. GUI testing and native child validation remain separate.
