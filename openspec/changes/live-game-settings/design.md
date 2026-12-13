## Context
A saved file is not necessarily a valid release. The engine appends speed and effective group to a committed line only after signed local activation.

## Goals / Non-Goals
Show publication status, not GPU acknowledgement, frame rate or game state. Do not auto-save, execute scripts on open or restart a running session.

## Decisions
Read only complete status lines from the running engine task. Distinguish fallback and active publication. Validate the UI using the existing Windows messages and the original project document bytes.

## Risks / Trade-offs
A bounded console can evict the last commit. In that case show no unproven version. Only trusted project launches provide process output.
