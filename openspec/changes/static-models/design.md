## Context

BE2 already carries GPU vertices including material flags, camera and behavior. Preserve that protocol. Keep old primitive-only scenes and lower-level packers operational.

## Decisions

- Scene node mesh may be a relative path ending in .glb and meshIndex a nonnegative integer (default 0 for GLB only). Mesh-local TRIANGLES, all selected primitives, positions + supplied normals or flat normals, optional indices. Scene controls transform, rgb, spin, tint and layer, not source scene hierarchy, skinning, animation, source textures or PBR. No network or external buffers. Guard file sizes, paths, duplicate fields, counts and arithmetic before allocating. Tools only; no glTF parser in the game.
- Root builds assets/models.graph.json (main, alternate group night; same behavior as behavior.graph.json, textures and audio; scenes models.scene.json and models-night.scene.json), original example model in assets/models/, read-scene and cook-scene, graph cache dependencies, tools/player.ps1 and iOS. Recipes include importer version and models; local preview observes changed nested files. Model scenes are pre-cooked BE2 binary and never inflated into generated code. Existing Wang geometry entry remains for primitive-only builds and for shared logic. Same caps and checks as downloaded BE2. When GraphRgb overrides tint apply it to tint nodes at embed time, preserve signed graph BE1 semantics.
- Platform packers accept additional optional string -BaseScene <absolute path to cooked .bemesh>. If specified, it is mandatory, not a fallback. Embedded scene bytes instead of primitive entry geometry on cold start; always run normal player lifecycle and validation, behavior, updates, GPU path. No new per-frame asset I/O. Windows uses RCDATA 303, Android assets/base.bemesh, Web base.bemesh, iOS Player/default.bemesh. Do not permit stale staged files or ignore invalid data. Existing primitive builds with no -BaseScene must work unchanged.
- Platform lanes verify an installed or browser model build from tools/player.ps1 <target> -Graph assets/models.graph.json. Test real hardware rendering, motion and runtime replacement. Keep platform documentation and isolated logs. Exercise bad input, reject regressions and never claim a device test from an export.

## Risks / Trade-offs

Mesh-space selection deliberately ignores source hierarchy and material appearance. Track unsupported features, triangle cap, developer signatures, target hardware, tool setup and remaining limits. No release until Apple device coverage.
