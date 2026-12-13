## Why
Distinct install/cache names alone do not reject a valid release from another game signed by the same key.
## What Changes
Bind player signatures to the persisted application ID on the publisher, each receiver and live preview. Exercise same-key wrong-game, unscoped, offline and downgrade cases.
## Capabilities
### New Capabilities
- `project-signed-updates`: verified project context for independent channels and bundle roots.
## Impact
New project feeds require republishing. No protocol fallback or old project cache migration. Existing non-project scene examples retain their format.
