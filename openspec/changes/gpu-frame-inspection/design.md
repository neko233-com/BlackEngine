## Decisions
Preserve slot size and attach a delayed (source sequence, GPU nanoseconds) pair; zero means unavailable. Preview is opt-in via dock-only WM_APP+33 with acknowledgement. Hold freezes only metrics; replay suspends simulation, restores the prior transport mode and never adds samples. Reject expired or incompatible captures.
## Ownership
Separate WGL and D3D12 lanes own backend timers and batch gating. Host owns bounded snapshots, transport and validation.
## Risks
Do not block the queue for query results or replay stale resources. Device timing is optional.
