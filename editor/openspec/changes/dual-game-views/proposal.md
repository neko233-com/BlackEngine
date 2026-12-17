## Why

Local multiplayer QA requires independent player lifetimes, input and saved data while authoring a single scene.

## What Changes

Two docked native Game views

## Capabilities

### New Capabilities
- `dual-game-views`: Two docked native Game views

## Impact

For Windows GPU gameplay projects, explicitly trust one Build via the selected engine. Check the preview profile marker and hash before start. Spawn two owned processes in kill-on-close jobs, dock their native GL windows in Game without copying frames. Hide on Scene or search. Use a per-user profile root and independent p1/p2; close gracefully before forced cleanup. No automatic project execution.
