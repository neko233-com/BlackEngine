## Context
Scene visibility and picking are separate from authored object state.
## Goals / Non-Goals
Allow disabling a whole authored branch without destroying local flags or deleting nodes. Not a dynamic runtime entity system.
## Decisions
Optional strict JSON boolean active defaults true, changed on selected rows only. Disabled descendants remain editable. Compute effective state in cached preorder before arranging slots. Skip inactive geometry in Scene, Game preview, picking and exports. Show a mixed checkbox for mixed local states, clicking it enables all. Restore exact previous source in one undo. Keep Ctrl+A for select all, use Shift+Alt+A to toggle activation.
## Risks / Trade-offs
Disabled references still require valid source. Purely inactive documents may be saved but are not playable until a renderable is enabled.
