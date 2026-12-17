## Context
Players already provide a shared held mask and fixed ticks. Use the project session as sole owner of the skill player and pose buffer.

## Goals / Non-Goals
Show editable gameplay, not a new engine dependency or an input ABI change.

## Decisions
At each simulation tick sample the mask once, advance the normal scene including pickup on press, then apply any new skill displacement once. Derive visual offsets from ability age, never render time. Reset replaces both gameplay and skill state. Keep movement and test fixtures for stock gameplay.

## Risks / Trade-offs
Project module loading, native compilation and actual devices are separate gates. Report unavailable hosts separately. Verify on isolated project and application identities.
