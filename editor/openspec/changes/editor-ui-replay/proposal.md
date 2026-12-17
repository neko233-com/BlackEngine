## Why
Unit tests cannot detect a real toolbar being covered, a pointer hitting the underlying view, or tab focus diverging from selection.
## What Changes
Exercise the production immediate-mode GUI and Editor from a temporary native harness using a recording graphics host and virtual pointer.
## Capabilities
### New Capabilities
- `editor-ui-replay`: non-interactive workspace drawing and input.
## Impact
Editor input boundary, offscreen test doubles, headless tools; no changes to Wang or GUI repositories.
