## Context
Unity 7 Scene grid snapping distinguishes incremental drags from automatic world alignment. BlackEngine has a horizontal infinite grid with camera-dependent density, world-axis translation, yaw only and proportional scale. Keep these axes and the existing ID and capture contracts.

## Goals / Non-Goals
Give artists a discoverable path to exact changes. Do not change game cameras, actor binding, on-disk settings or require a new package. No vertex snapping or rotated grid in this change.

## Decisions
Use a session-local Settings object on Navigation. Default grid unit 1, rotation 15 degrees, scale factor increment 0.1. Ctrl toggles incremental Move when automatic snapping is off and suspends automatic snapping when on. Ctrl-only yaw and scale operate on angle and relative multiplier. World pushes round each selected source position independently. Dragged followers instead retain the old group relationship. Adaptive grid rendering must stay bounded; preserve old behavior when off.

## Risks / Trade-offs
Suppress no-ops and reject invalid batches. Keyboard focus and native capture require real HWND tests. Math and push candidates: Snapping.wang lane. Handles and grid: Scene.wang, Grid.wang, Perspective.wang lane. UI: Workspace.wang. Window probe: tests/snapping_ui.*. Do not change other repositories.
