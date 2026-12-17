## Context
The source stores a local position and yaw. The geometric preview resolves parents into world transforms and may separately offset gameplay slots. The reference interaction is [Move Gizmo and tool handle rotation](https://docs.unity.com/en-us/engine/7000.0/manual/working-with-scenes/scenes-manage-gameobjects/positioning-game-objects).

## Goals / Non-Goals
Drag one or two axes, including rotated children, in both projections. Not a grid rotation editor, arbitrary 3-axis rotations, pivot editing or vertex snapping.

## Decisions
Compute Move basis from the camera and resolved active world yaw. Keep the projected basis at pointer-down. Use one geometric representation for drawing and picking planar handles. Invert the projected axis pair and perspective divide, reject degenerate directions. Map increments in the chosen space before rotating local deltas into world space. Keep free center behavior and add Shift-center for view-plane movement. Multi-selection follows the resulting world delta; the existing ancestry conversion persists only local coordinates. Leave Scale local and Rotate around Y.

## Risks / Trade-offs
Local movement with snap uses relative increments, not a rotated absolute world grid. Shift away from the pivot must remain additive selection. Esc, capture loss and invalid geometry must not produce partial edits.
