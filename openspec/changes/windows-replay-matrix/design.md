## Context
Use real window events on a hidden HWND and the normal fixed-step clock. Keep the player's GPU pipeline and template code intact.

## Goals / Non-Goals
Compare poses against a separate mathematical model; detect blank frames. This is neither a visual quality oracle nor one installation per case.

## Decisions
Permute all 17-bit inputs, reset before each, replay three direction-duration pairs in one of four camera/action modes, then record the final pose, phase, RGB signature and coverage. Validate outside the game so the implementation cannot serve as its own oracle.

## Risks / Trade-offs
Use 320x240, fixed speed and one private Windows process per shard. Signatures may collide or vary by hardware, so never use them for case cardinality.
