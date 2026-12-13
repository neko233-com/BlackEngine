## Why
Overlapping geometry is difficult to work on when every object is always visible and pickable. Users should not have to move or delete foreground objects to edit what is behind them.
## What Changes
Add editor-only visibility and picking columns, shortcuts, temporary isolation, per-user settings and native viewport regression coverage.
## Capabilities
### New Capabilities
- `scene-visibility`: Work on overlapping objects without changing the authored scene.
## Impact
Wang workspace, hierarchy, scene render/pick passes and user-local preferences. No change to project schema or player.
