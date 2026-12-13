## Context
Project-owned Scene and Game actions need the same validated registration path as existing toolbars.

## Goals / Non-Goals
Accept two additional case-sensitive zones without adding command types, execution privileges or project files. No arbitrary widgets or script execution on open.

## Decisions
Keep BEUI1, expand only its zone allowlist, and reuse existing command routing. Both repositories must accept the new zones.

## Risks / Trade-offs
Older readers reject unknown zones. Re-register using a legacy zone before downgrading.
