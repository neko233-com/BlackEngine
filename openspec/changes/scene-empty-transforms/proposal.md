## Why
Designers currently need a visible mesh to group scene objects. A structural transform must not add pixels, triangles or gameplay bindings.
## What Changes
- Add empty root, child and parent commands with rename and undo.
- Support grouping selected sibling subtrees without changing their world poses.
- Exclude structural rows from geometry, materials, label ownership and picking.
## Capabilities
### New Capabilities
- `scene-empty-transforms`: author, manipulate and preserve transform-only scene nodes.
## Impact
Editor model, Hierarchy, Inspector, Scene and shortcuts. Requires the paired BlackEngine scene-empty-transforms change.
