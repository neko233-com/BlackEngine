## Why
Scene authors need project vocabulary, conditional display and guidance without forking the Inspector.

## What Changes
An optional, bounded Editor/inspector.beui customizes existing single-selection Scene fields. Invalid declarations fall back to normal controls with a visible warning.

## Capabilities
### New Capabilities
- `inspector-field-rules`: bilingual declarative Scene field customization.

## Impact
Editor only. Reuses native Inspector widgets and scene document history. No executable project extensions or changes to player data.
