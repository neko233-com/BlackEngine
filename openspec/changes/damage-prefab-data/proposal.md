## Why
A sprite assignment needs its own editable document. The game source, artwork and editing scene are not appropriate stores for the damage component's configuration.

## What Changes
Read, modify, undo and explicitly save an existing assets/damage.prefab for the opt-in damage template. Reject invalid values before they can replace the current draft.

## Capabilities
### New Capabilities
- `damage-prefab-data`: Validate and persist digit mappings and script bindings.

## Impact
Only the editor prefab model and its tests. Scene node selection, the Inspector and native player build are integrated separately.
