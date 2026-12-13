## Context

The two views share geometry but use separate visibility and selection. The player uses dominant-axis UV projection before spin and actor animation.

## Goals / Non-Goals

Match static surface evaluation, not Play animation, runtime hot state, post effects or a new PBR system. No game scripts or shader code from assets.

## Decisions

- Editor integration owns scene/workspace and fixed shader sources; asset lane owns surface_assets and material_catalog; QA owns material_ui. Separate wang-gui change owns GL state.
- Decode per source revision. Cache bounded raw RGBA layers under the main group. Check file stamps outside draw; invalidate together and release before window close.
- Keep ID and outline passes unshaded. On unsupported hardware show a diagnostic with the existing fallback. No writes to projects.

## Risks / Trade-offs

Imported normals or formats beyond the editor reader can differ from a bake. Keep the limits visible. Compare actual framebuffer pixels, not object settings alone.
