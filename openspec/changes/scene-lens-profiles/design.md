## Projection
For each axis use pixel focal length = dimension / (2 tan(half field angle)). Use the larger requirement so neither cap can be exceeded. Measure the Scene rectangle, not the client or desktop. Classic retains height × 1.12. The existing lens places the eye at focal length / zoom from its pivot, preserving focal-plane scale and pan. Rendering, CPU projections, ground rays, picking, move handles and fixed-eye navigation use the same lens.

## Interaction
Defer interaction with a changed perspective lens until a redraw. Ignore lens changes while dragging. Orthographic projection ignores lens choice. Hiding slot labels omits their hit regions, not actor geometry. The grid switch is independent of snapping. These choices live on each navigation object, not in a scene or player configuration.
