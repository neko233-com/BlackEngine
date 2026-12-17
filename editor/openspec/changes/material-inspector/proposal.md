## Why
The scene cooker already consumes layer, spin and tint. Artists currently need to leave the Inspector to edit them, and cannot see which texture file an index maps to.

## What Changes
Expose actual graph layers and renderer flags alongside base color. Keep changes in the scene's normal undo, save and build path. Do not invent a new shader format or execute game code.

## Capabilities
### New Capabilities
- `material-inspector`: search, inspect and edit existing renderer bindings.

## Impact
Editor only: workspace, search, read-only catalog, selection transactions and native tests. Existing scene, graph and player contracts remain unchanged.
