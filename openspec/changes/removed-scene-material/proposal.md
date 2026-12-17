## Why
Removing a material component must preserve geometry without reviving the legacy binding defaults of node 1.

## What Changes
Allow an explicit false-only material marker on geometric scene nodes. Normalize its cook-time properties at read time so all existing emitters share one policy.

## Capabilities
### New Capabilities
- removed-scene-material: explicit absence of a node material without removing the mesh.

## Impact
Engine scene validation and cooking only. No changes to BE2, GPU runtime, templates, Wang APIs or editor code in this change.
