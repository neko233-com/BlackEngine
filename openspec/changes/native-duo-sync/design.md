## Context
Two independent GPU processes use a shared build, separate locks and a developer-started WebSocket server. This is not a production Internet service.

## Goals / Non-Goals
Exercise real input and rendering. Do not replace Wang gameplay, invent player entities, persist session data, implement remote administration or connect by default.

## Decisions
- Use a fixed loopback endpoint and literal constrained room names. Isolate transport from the frame thread; admit bounded packets in order.
- In frame mode wait for both input masks and advance one shared-avatar Wang tick using their union. In 3D state mode project P1's phase and 68 pose scalars onto P2. Restore neither player's offline save; do not commit network state or apply divergent offline feeds.
- Reject one-sided pause and single step. If either client leaves, a new pair must be started. Keep ordinary Duo unchanged.

Projects can override shared input via a compiled Wang callback. It receives both masks and the relay tick on both processes; no network data is interpreted as code. Solo and snapshot mode retain the original project entry.

## Risks / Trade-offs
One acknowledged input per tick limits throughput; not prediction or rollback. Snapshot mirrors are not save files. The same binary on both seats is a precondition for deterministic play; frame mode is not an anti-cheat system.
