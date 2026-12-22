## Why

The water template repeats one pose, camera changes cut abruptly, character submission scales with actors, and view-dependent sky rebuilding adds work during movement.

## What Changes

- Add interruptible upper-body actions, walk transitions, camera easing and a localized interactive HUD.
- Provide reusable ordered batching, native camera composition, a water simulation library and GPU skybox support. Integrate them in the template and compare with the previous path.

## Capabilities

### New Capabilities
- `anim-girl-action-blending` — composable movement, rendering and control.

## Impact

Shared engine modules and the sibling template only. No distribution or full-suite validation.
