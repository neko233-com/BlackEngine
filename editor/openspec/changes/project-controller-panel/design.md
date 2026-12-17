## Context
BlackEngine/tools/gamepad-map.ps1 defines the file and defaults. Start+Select remains reserved. The file is optional, compiled into the host and not an asset hot update.
## Goals / Non-Goals
No project execution during read/edit. Use the existing GPU modal. All 18 controls, 0..127 masks, multi-bit aliases, no raw JSON typing. Not physical controller capture or changes to keyboard/touch.
## Decisions
Virtualized standard controls left, selected actions right with a seven-bit checklist. Explicit save only; compact override-only output. Keep the panel open when a draft would be lost. Refuse saves to invalid, changed or linked files. No mutation of identity, game or scene history. Test HWND with a fresh disposable ID.
## Risks / Trade-offs
Windows-only host verification; gamepad map changes require a fresh build. Preserve unknown external changes by refusing rather than merging.
