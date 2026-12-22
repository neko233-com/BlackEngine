## Context

The hand, bag and shop share an EventSystem. Their slot order is stable across viewport changes. The focused slot can change before a pointer gesture commits.

## Goals / Non-Goals

Preserve completed transactions and focus. Leave layout, drag capture, inspection, physical key states, time and transient messages with the current window. No cloud synchronization or untrusted account data.

## Decisions

- Collection.wang owns a canonical versioned record and validates IDs, placement and derived counters before mutation. Its checksum identifies accidental damage.
- SaveSlot.wang uses the Wang file root and atomic replacement. Missing or unreadable data leaves the board unchanged. SaveKeys.wang and src/Window.wang share input gating with confirmation and inspection. src/Board.wang shows the bindings and result.
- SaveProbe.wang uses the normal AppKit window and a dedicated disposable file root. Compare the resumed hand to the saved hand at a fixed animation phase and perform the same next action.

## Risks / Trade-offs

Only one local slot is supported. Last explicit save wins. A failed read does not automatically repair a file. Treat a changed slot layout or incompatible rule set as a new record version.
