## Why
Artists should be able to adjust a live project's particle presentation without rebuilding the player or restarting the match.
## What Changes
Add a signed BPK4 gameplay header, native candidate creation and per-renderer commit. No new executable update surface.
## Capabilities
### New Capabilities
- `live-particle-settings`: atomic emitter updates on a scoped asset channel.
## Impact
Publishers, cache readers, project gameplay and preview. Older readers reject BPK4; use separate feeds until upgraded.
