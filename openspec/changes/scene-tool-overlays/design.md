## Context
Scene owns the final interactive draw in split view. Later hit rectangles take priority over geometry.
## Goals / Non-Goals
Retain existing actions and shortcuts. Show the actual world basis, not local object rotation. Do not add nonfunctional layer controls.
## Decisions
Use one layout for rendering and hit regions. Below wide-panel width, compact selected captions without dropping actions. Render icons with native GUI primitives. Derive the compass from the current camera basis, independent of zoom or translation.
## Risks / Trade-offs
No UI activation in background verification. Geometry checks do not establish GPU appearance.
