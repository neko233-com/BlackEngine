## Why

The Material Inspector changes a layer, but only the tile and a rebuilt player show it. Artists cannot judge scale, tint or placement on the mesh before saving.

## What Changes

Render lit, textured 3D meshes in the native Scene and stopped Game view. Preserve selection, camera navigation, edit history and player isolation. Expose missing-resource diagnostics.

## Capabilities

### New Capabilities
- `scene-material-preview`: material-aware edit-mode mesh submission.

## Impact

Editor scene, workspace, asset cache, tests and the separate wang-gui compatibility mesh shader API. No asset format or player changes.
