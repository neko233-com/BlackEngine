## Context
The controller page already has keyboard navigation, an independent draft, mask editing and revision-checked publication.
## Goals / Non-Goals
Reuse this behavior with a second model and template-specific defaults. No gameplay execution, system-wide hooks, project script editing, rebinding editor shortcuts, live update or change to touch controls.
## Decisions
Share compact serialization, validation and same-directory replacement; derive file name and schema from a fixed device selection, never a supplied path. Keep Windows key identification in a small module. An explicit locate button consumes the next supported workspace key, not text, and can complete an armed swap. Esc cancels before leaving the page. Keep existing Gamepad, Post and Editor hit locations.
## Risks / Trade-offs
Location follows virtual keys in the focused Windows editor; Num Lock affects keypad events. Runtime host support is verified independently by the engine. Stale edits cannot be merged automatically.
