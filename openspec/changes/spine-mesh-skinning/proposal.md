## Why
Enable bone-skinned atlas meshes alongside region attachments.

## What Changes
Extend the bounded JSON path and add ordered surface sampling. No linked meshes, deform timelines or changes to trusted absolute keyframes.

## Capabilities
### New Capabilities
- `spine-mesh-skinning`: Enable bone-skinned atlas meshes alongside region attachments.

## Impact
Loader lane owns parsing, round-trip and load tests; sampling lane owns the batch, pose and mixed tests in the same spine43 package.
