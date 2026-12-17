## Why
Material has only a foldout and color operations. Artists need to remove the component itself without deleting the mesh or shared assets.
## What Changes
Expose a remove button, component menu action and Add Material. Persist the distinction between default and absent material.
## Capabilities
### New Capabilities
- `inspector-material-removal`: reversible component membership for scene meshes.
## Impact
Scene JSON, Inspector, editor preview, sibling engine reader. No change to the cooked binary format.
