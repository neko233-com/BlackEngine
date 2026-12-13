## Why
Hierarchy currently sends Rename to Inspector, treats secondary click like primary selection and offers only one of the supported primitives. These interrupt multi-object workflows.

## What Changes
- Inline F2 rename with explicit commit and cancellation.
- Preserve a batch on context click and expose the supported primitive set.

## Capabilities
### New Capabilities
- `hierarchy-context-authoring`: contextual editing of scene rows.

## Impact
Editor only. No new scene format or Player API.
