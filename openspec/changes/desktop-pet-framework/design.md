## Context

The package returns integer positions in logical desktop coordinates. A screen's work area excludes reserved space. Left and upper neighbouring screens may use negative coordinates.

## Goals / Non-Goals

- Keep simulation deterministic with a caller-provided elapsed time and bounded catch-up.
- Verify the shared logic without a window, then distinguish the HD client from the optional transparent companion.
- Exclude login items, global input hooks, persistence, network services and installation.

## Decisions

The core has no GUI dependency. The separate demo uses the existing Wang GUI Git tag and native OpenGL context. It draws an original cat using a precomputed ellipse table. The macOS adapter queries AppKit's visible frames, window opacity and mouse-ignore state. It only accepts handles for the caller's disposable preview window.

Frames accumulate elapsed microseconds at 60 ticks per second with a limit of eight steps per presentation. Missed ticks are counted. Scale is expressed as an integer percentage of a 200-point canvas. The actual square is limited to the work area before repositioning the foot anchor.

## Risks / Trade-offs

AppKit's surface opacity depends on the available legacy OpenGL surface. The desktop preview checks API state and the proof requires real alpha in its own back buffer. Pointer pass-through is window-wide and updated at the polling cadence.

Win32 and X11 use binary window regions. A geometry-only pass of the same Cinder brush emits sorted horizontal runs before rendering. A clipped back buffer would lose pixels outside the previous shape. The Win32 adapter targets the caller's current WGL window and primary work area. The X11 adapter targets the caller's current GLX drawable on the default screen, requests an unmanaged borderless window and raises it on mapping only. It requires little-endian LP64 and SHAPE. Neither adapter promises a translucent surface or routing through decorative pixels. Wayland sessions reject shaped mode. Windowless tests check the geometry and native record layout only.
