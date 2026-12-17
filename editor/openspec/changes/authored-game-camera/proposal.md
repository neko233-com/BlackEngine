## Why

The stopped Game view used a fixed orthographic diagram even after changing the scene camera. Authors could not frame a shot or tell what a lens change would do before rebuilding.

## What Changes

Default the stopped Demo3D Game pane to the saved camera, expose lens and camera pose editing and show the frustum in Scene. Keep the old diagram available by explicit choice.

## Capabilities

### New Capabilities
- `authored-game-camera`: static projection, preview controls, scene camera editing and guides.

## Impact

Native editor only. Reuse existing scene keys, validation, revision and player projection. No automatic Play or source changes on open.
