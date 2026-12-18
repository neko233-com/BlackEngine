## Context
No HWND or desktop input is permitted during automated verification.
## Goals / Non-Goals
Render the production workspace UI at design resolution. GPU depth, text raster precision, OS capture and player windows are separate checks.
## Decisions
Stage reviewed source only. Use the same Gui.wang, poll, hit stack, editor.event and draw. Swap the OS input adapter, GUI platform backend and projection/readback adapter only in the test build. Replay primitives use software projection and sample depth for a single pick pixel. Use fresh local project and profile roots. Record coordinates, colors, text and clips for software replay.
## Risks / Trade-offs
A fake host is not a security sandbox. No project argument, plugins, external play, clipboard or unreviewed input scripts.
