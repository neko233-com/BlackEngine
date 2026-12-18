## Decisions
Use explicit per-workspace state. Validate the project manifest before reading document contents. Keep the original revision as the conflict boundary. Snapshot validated dirty scene and game settings locally during idle checks, never write an original on recovery. Restore only by user action with matching disk revision and undo support. Reject stale local writers. Keep indexes consistent on edit, undo, fold and refresh.

## Ownership
Document lifecycle, asset browser and hierarchy cache have separate implementations and regression probes. The workspace integrates the caches, draft storage, context switching and status UI. Engine tools expose pending tasks and evidence.

## Risks
Crashes before the next checkpoint can lose recent changes. Filesystem locks do not coordinate all external programs. Native microbenchmarks measure selected paths only.
