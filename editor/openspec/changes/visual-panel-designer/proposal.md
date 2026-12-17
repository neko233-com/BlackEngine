## Why

Creating a project panel required editing tab-separated text and checking it in the live workspace. Designers need the same layout and bindings while editing without activating tools or changing a scene.

## What Changes

- Open a bilingual panel designer from F9 with reorderable rows, undo, redo and explicit saves.
- Preview the project theme at two widths with the existing panel renderer.
- Add a one-step audio snapshot page using validated F8 data.
- Exercise simultaneous edits and invalid inputs in isolated projects.

## Capabilities

### New Capabilities

- `visual-panel-designer` covers editing, preview, safe publication and the audio preset.

### Modified Capabilities

None.

## Impact

The editor accepts additional metric and action names in BEPANEL1. Older builds reject files containing the new bindings. Existing files need no migration. No new player dependency or device permission is required.
