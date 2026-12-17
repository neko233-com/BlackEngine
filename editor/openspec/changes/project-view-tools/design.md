## Context
Project authors need commands alongside Scene and Game instead of competing with global transport controls.

## Goals / Non-Goals
Read scene and game toolbar zones, draw controls in free view header space, and retain the existing command palette and confirmation flow. No arbitrary widgets or script execution on open.

## Decisions
Keep BEUI1, expand only its zone allowlist, and reuse existing command routing. Both repositories must accept the new zones.

## Risks / Trade-offs
Older readers reject unknown zones. Re-register using a legacy zone before downgrading.
