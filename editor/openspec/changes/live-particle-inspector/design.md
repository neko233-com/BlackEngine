## Context
The sibling engine now publishes BPK4 parameters in a local signed catalog.
## Goals / Non-Goals
Keep existing draft and concurrency checks. Do not start a player from the panel or claim a rendered frame from a publication.
## Decisions
Permit only Live and CodeLive tasks, not Play, Duo or package operations. Derive the mode from complete committed lines, never from draft values. Warn that a stripped player needs relaunch.
## Risks / Trade-offs
Earlier engines do not report particle fields. Keep accepting BPK3 and never infer a particle commit from a save.
## Ownership
Workspace and panel changes are separate from source summary/parser tests and HWND verification.
