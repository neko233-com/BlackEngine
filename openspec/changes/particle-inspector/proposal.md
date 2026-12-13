## Why

GPU gameplay projects can opt into particle effects without editing gameplay source. Artists need an explicit render-space switch and safe editing without running a project.

## What Changes

- Expose a bilingual Tools command for a native particle Inspector.
- Support creating and editing assets/particles.json with validation, undo/redo and conflict-aware saving.
- Verify the real Wang workspace in disposable GPU projects.

## Capabilities

### New Capabilities

- `particle-inspector`: native authoring for optional particle configuration.

### Modified Capabilities

None.

## Impact

Editor only. The engine owns the player schema and rendering; other documents, CLI arguments and the installed product are unchanged.
