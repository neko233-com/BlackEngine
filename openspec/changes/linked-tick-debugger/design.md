## Context
The local relay carries strict ordered frames or P1 snapshots. Only the producer P1 may gate new ticks. Editor lane: src/workspace.wang, src/duo.wang, src/linked_debug.wang and tests/linked_debug.test.wang. Integration lane: verify-network-duo.ps1 and tests/duo.wang.

## Goals / Non-Goals
One network tick per accepted step; neither an offline game pause nor arbitrary time travel.

## Decisions
Finish any in-flight tick. P1 sends {"op":"hold","tick":N} at the last confirmed tick N, waits for its echo and refreshes every five seconds while paused. Both receive identical holds, no simulation advance. Keep any already submitted P2 input for the next frame. An embedded player answers WM_APP+31 wParam 4 with 1 while running or awaiting confirmation, or N+2 while held at N; 0 is unsupported. Commands 5 pause, 6 step and 7 resume are P1-only. Existing 0..3 remain independent transport, 3 handshake on either mode. Only acknowledge pause in the Editor on equal held responses. Fail closed on peer loss.

## Risks / Trade-offs
On Windows x64, confirmed holds return pose hash + 1 for command 8 and VFX hash + 2 for command 9 (1 when absent); both return 0 outside a confirmed hold. Diagnostic hashes are not full state equality. A mismatch cancels the queued burst, not the entire session. Only explicit user input may advance from a mismatch.

Avoid a session timeout during inspection; disconnected sockets and invalid packets still fail. Poll only with bounded sends and preserve the existing local service opt-in.
