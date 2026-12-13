## Context
Two native project players own their own WGL, simulation and local save profiles. Each starts as a hidden window and the editor reparents it using SetParent.

## Goals / Non-Goals
Permit explicit play, pause and single-step only for a profiled player docked into an editor. Retain the behavior of standalone and undocked players. No debug service, global keyboard hooks, user desktop key injection or new launch argument.

## Decisions
- Require a p1/p2 profile, WS_CHILD and a WangGpuDesktop parent. WM_APP+31, lParam=0: wParam 0 play, 1 pause, 2 pause and queue one simulation tick, 3 handshake. Return 1 when supported. Reject other values. A handshake is capability detection, not authentication.
- Ctrl+P, Ctrl+Shift+P and Ctrl+Alt+P on the focused game child post WM_APP+32 to that parent, wParam 0 stop, 1 toggle pause or 2 step; lParam is the child HWND. Ignore auto-repeat. No gameplay hotkey interception in an undocked game.
- While docked and visible, play even when the editor has focus. Preserve focus rules for input and sound. Pause clears clock debt, retains rendering, disk polling and scene state. Each step consumes exactly one fixed tick, including when speed is not one, then restores the effective speed. Queue rather than collapse consecutive step commands.

## Risks / Trade-offs
Window messages coordinate trusted local windows and are not security boundaries. A stopped process cannot acknowledge commands. An editor should verify ownership and use bounded message waits.
