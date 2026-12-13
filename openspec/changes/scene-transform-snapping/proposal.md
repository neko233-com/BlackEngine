## Why
Scene handles only support free drags. Authors need predictable incremental transforms and exact world-grid placement without typing each coordinate or losing group spacing.

## What Changes
- Add a searchable Scene snap menu with per-session movement, rotation and scale steps, automatic Move snapping and keyboard shortcuts.
- Integrate modifier-aware snapping into the existing orthographic and perspective handle transactions.
- Align selected authored positions to the world grid on demand, without changing player layout offsets or project settings.

## Capabilities
### New Capabilities
- `scene-transform-snapping`: numeric handle increments and world-grid alignment.

## Impact
Native Editor only. No new player schema, runtime or automatic project execution.
