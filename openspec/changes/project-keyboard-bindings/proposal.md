## Why
Gameplay creators need a discoverable way to change keyboard actions without editing source or changing controller mappings.
## What Changes
- Add a bilingual Keyboard page for the two gameplay templates, with a searchable virtual list and explicit key selection.
- Read and save a guarded project keyboard.settings.json, with independent history.
## Capabilities
### New Capabilities
- `project-keyboard-bindings`: project keyboard mapping and explicit save.
### Modified Capabilities
None.
## Impact
Editor Project Settings, workspace events, Project browser and tests; depends on the matching engine build-time be.keyboard/1 contract.
