## Context

Game and Scene share meshes, material evaluation and a GL context. Scene retains independent controls and its own projection for ID picks.

## Goals / Non-Goals

Show the authored lens and static world in the current Game rectangle. Actors use editor slot positions, not gameplay simulation. Never run project code to frame a shot. This is not runtime camera animation or an extra camera entity.

## Decisions

- shot.wang owns syntax, validation and BE2-equivalent column-major matrices. shot_gizmo.wang owns clipped Scene guides. shot_ui owns real native input, projection and disk checks. Integration owns view and Inspector routing.
- Use a viewport-local projection and restore full viewport, clipping and matrix state on return. Read the camera on revision changes, never per triangle. Invalid inputs get an explicit error, not a default camera.
- Preview mode and guides are session preferences. Editing eye, target or vertical FOV participates in scene history. Editing cannot silently switch to the game settings document.

## Risks / Trade-offs

Portrait fit follows the player, not an unconditional vertical FOV. Validate both orientations, UI focus and old diagram isolation. Game visibility does not inherit Scene eye masks.
