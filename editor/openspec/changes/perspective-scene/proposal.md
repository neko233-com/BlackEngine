## Why
Orthographic ground movement cannot show depth changes, and orbiting the pivot when looking around is not first-person flight.
## What Changes
Add a perspective lens to the native Scene view, matching rendering, picking, navigation and grid. Keep the existing orthographic layout.
## Capabilities
### New Capabilities
- perspective-scene: depth-aware 3D navigation and editing
## Impact
Only the Editor Scene camera and interactions; no game camera or asset migration.
