## Why

Scene authors currently have to invent a visible mesh to group child transforms. This adds vertices, material bindings and possible actor slots to packaged scenes.

## What Changes

- Represent a transform-only node with mesh `empty`, no render fields and normal hierarchy validation.
- Keep it visible for scene inspection and resolve its descendants before omitting it from BE2.
- Reject all-empty builds without replacing usable output.

## Capabilities

### New Capabilities
- `scene-empty-transforms`: non-rendering transform nodes in be.scene/1.

## Impact

Engine lane owns tools/read-scene.ps1, tools/cook-scene.ps1, tools/player.ps1, tools/test-empty-transforms.ps1 and accompanying AGENTS.md, docs/players.md, docs/interface-lock.md. Editor work is isolated in its sibling repository. No player ABI change.
