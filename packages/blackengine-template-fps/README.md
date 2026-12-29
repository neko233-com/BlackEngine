# BlackEngine-template-FPS

A short tactical extraction mission in Wang. Defeat the four-legged guard, pick up the gold keycard and reach the green extraction zone. The desktop view builds a 3D station from the same grid that governs movement and line of sight in `src/Fps.wang`.

Run from this package inside the BlackEngine checkout. The player uses desktop OpenGL 2.1 with mipmap generation, depth textures, eight fragment texture units and two simultaneous RGBA16F color attachments. Unity and Unreal Editor are not required.

```powershell
pwsh -NoProfile -File ./run.ps1 -Mode play
```

Controls: WASD move and strafe, Q/E turn, Tab toggles aim, Shift sprints (K toggles), left click or Space fires, R reloads, G throws a grenade, F interacts, V cycles material views, I cycles lighting views, L switches the warm light, and Esc quits. Clear the guard, secure the intel, then reach and activate extraction. The system language selects Simplified Chinese, Traditional Chinese, or English.

You start with two grenades. A throw travels along your facing direction and stops at walls. The fuse lasts 66 ticks. Cover blocks damage, and a nearby blast can hurt you. The orange-suited crew member walks toward extraction and does not participate in combat.

## Render views

[BlackEngine RealtimeGI](../BlackEngine-RealtimeGI/README.md) is enabled by default. Press **I** to cycle through the direct vs. full split, indirect diffuse (3× gain), specular reflections (2× gain), direct lighting alone and gameplay. Use **L** to switch the warm light and **G** to see the blast light the corridor.

Press V to compare base color against lighting and post-processing at the same camera position. Press V again to inspect normals, occlusion/roughness/metalness and key-light visibility. A third press restores gameplay. Simulation continues in every view.

- `Lighting.wang` uses a GGX material model, normals and packed ORM textures. A 2048×2048 depth map with 3×3 PCF filters key-light shadows. Local lights respond to gunfire and detonations. The 56×15×70 world volume uses 0.30 m cells and two diffuse bounces. Static occupancy comes from indexed station meshes. The crew and guard use moving boxes for secondary-ray occlusion.
- The polished deck uses a half-resolution reflected camera with animated geometry. Other opaque surfaces use screen traces with world-space fallback. The view model and HUD stay out of reflections.
- `Post.wang` uses reusable BlackEngine RenderGraph RGBA16F targets, reduced-resolution volumetric lighting, separable bloom, filmic tone mapping and PostFX edge smoothing. The HUD is drawn last.
- `Crew.wang` uses the same 19-joint GPU pose in both color and shadow passes. The arms follow the rifle and grenade throw. The four-legged guard uses its bind pose.

Gameplay API: `New()` creates a mission state, `state.Step(input)` advances one simulation tick, and `Demo()` replays the extraction. `tests/Fps.test.wang` covers hitscan, armor, sprint, collision, reload, grenade timing and cover, objective gating, and deterministic replay.

```powershell
pwsh -NoProfile -File ./run.ps1 -Mode verify
pwsh -NoProfile -File ./run.ps1 -Mode smoke
pwsh -NoProfile -File ./measure-gi.ps1
```

`verify` runs FPS, SLG, and simulation management gameplay suites on both VM and native backends, then compiles the window entry. `smoke` saves 19 frames at 1920×1080 to `window/build/shots/` (BMP, plus PNG on macOS) and compares diffuse response, the reflected guard and light restoration. `measure-gi.ps1` runs two 48-frame batches per mode with eight warm-up frames each. It measures scene and PostFX, excluding HUD, presentation and screenshots. Mode 6 is direct only and mode 0 is full rendering. It reports unavailable GPU counters explicitly. `window/wang.lock` pins the same `wang-gui` release tag and commit as the editor.

## Art

The demo includes selected unmodified `FBX (Unity)` and Z-up `FBX` models and PNG textures from two [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) kits by Quaternius.

- [Modular Sci-Fi MegaKit, Standard](https://quaternius.itch.io/modular-sci-fi-megakit) supplies the station walls, deck, door, lights, cargo crates, barrels, cables, trim sheets and decals. [Original license](window/assets/Station/License_Standard.txt)
- [Sci-Fi Essentials Kit, Standard](https://quaternius.itch.io/sci-fi-essentials-kit) supplies the rifle, QuadShell guard, grenade and keycard with their textures. [Original license](window/assets/Equipment/License_Standard.txt)

`window/assets/Unreal` contains Z-up models from the kits’ standard `FBX` directories. BlackEngine reads those modules directly. This demo implements its shaders in Wang and GLSL without UE project files or plugins.

- [WRAD ARMS](https://wriks.itch.io/wrad-arms) by wriks, licensed under [CC0](window/assets/Crew/LICENSE.txt). The view model uses the original FBX and pale albedo texture with shader-driven gloves and cuffs.
- [Cesium Man](https://github.com/KhronosGroup/glTF-Sample-Assets/tree/main/Models/CesiumMan) © 2017 Cesium, licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). `Crew.mesh` repacks the original vertices, indices, weights and 48 joint animation samples. The demo adjusts helmet proportions and replaces the logo texture with a new suit material. Retain credit, the license link and this description of changes when distributing the adaptation.
