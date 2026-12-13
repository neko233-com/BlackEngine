## Why
Hierarchy sibling order alone cannot model a moving group of objects. Artists need to attach static objects without the placement jumping between Scene and the built game.
## What Changes
- Use stable optional parent IDs, ordered subtrees, local Inspector values and resolved world geometry.
- Add direct row-center attach and drop-on-scene detach alongside existing gap actions.
## Capabilities
### New Capabilities
- `scene-parent-transforms`: local and world authoring in native Hierarchy and Scene.
## Impact
Editor source validation, workspace, drawing and interaction, paired BlackEngine scene cooker. No runtime scene graph ABI or automatic migration.
