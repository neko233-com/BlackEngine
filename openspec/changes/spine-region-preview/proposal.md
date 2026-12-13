## Why
Artists need to check attachment alignment, tint, animation timing and perspective in the Editor rather than building gameplay just to inspect a Spine export.

## What Changes
- Add an explicit Project command for selected .spine.json data with optional sibling atlas and PNG.
- Inspect bones, animations and playback in a common World / Canvas view with native GPU rendering.
- Keep normal script/JSON activation and the editor-only trust boundary.

## Capabilities
### New Capabilities
- `spine-region-preview`: read-only local skeletal animation and atlas inspection.

## Impact
Depends on the sibling engine's Spine subset and wang-gui's projective regions. Extend the installed source snapshot; no dynamic code loading or game format changes.
