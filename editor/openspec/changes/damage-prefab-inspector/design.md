## Context
The authoring scene and the sprite game have different lifetimes. Use the scene node ID as the owner, never a row index. The project keeps its own implementation.

## Decisions
Show the component inspector for projects with an existing damage.prefab and damage_binding.wang. Keep the normal Inspector accessible. Release on a valid target commits one transaction; lost capture, blur, resize, Esc and unrelated releases cancel. Changes are drafts until an explicit save. Run/build requires a clean prefab, and scripts do not execute on import. Glyphs reference 32 px cells on the current atlas; the same tile number selects day and night sprites.

## Limits
One damage component per opted-in project. Editing a binding requires rebuilding gameplay. No runtime script evaluation.
