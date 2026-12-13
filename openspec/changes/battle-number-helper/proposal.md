## Why
Damage events need to carry identity, numeric content and style rather than just a position.
## What Changes
Add a project-owned BattleNumberHelper, signed bitmap digits and per-hit animation.
## Capabilities
### New Capabilities
- `battle-number-helper`: session-scoped event dispatch and animation.
### Modified Capabilities
None.
## Impact
New damage and Arcade projects only. Preserve the generated binding contract for custom scripts.
