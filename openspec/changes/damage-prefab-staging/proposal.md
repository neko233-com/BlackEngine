## Why
The Inspector edits a data-only sprite prefab, while the GPU player compiles project Wang sources. A stale factory must not silently ignore an edited component.

## What Changes
- Bind one damage prefab to a stable main-scene object for an explicitly authored 2D project.
- Regenerate a deterministic project-local adapter only in the isolated build tree. Refuse invalid data, path aliases and dangling dependencies.
- Compare the actual staged adapter when checking trusted code reload, preserving the existing gameplay and framework checks.

## Capabilities
### New Capabilities
- `damage-prefab-staging`: validated damage prefab and component factory staging.
### Modified Capabilities

## Impact
Engine tools only: stage-game, stage-damage-prefab, reload-schema and test-stage-damage-prefab. The sample project and Editor have separate owners. No template pin, player ABI or network protocol change.
