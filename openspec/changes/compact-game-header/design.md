## Context
The view starts at y=134. Both layouts and the docked player must keep this rectangle.
## Goals / Non-Goals
Share single-player controls and retain dual-seat behavior. Do not simulate display switching.
## Decisions
Use a pure width budget for the second row and menu anchors. Narrow docks shorten captions. Show rotation only on non-square profiles. Keep duo seat controls independent.
## Risks / Trade-offs
Verify widths without opening an HWND. Native pixels and mouse behavior require a separate authorized run.
