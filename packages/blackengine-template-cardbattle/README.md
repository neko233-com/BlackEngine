# BlackEngine-template-CardBattle

Self-contained pure-Wang 3D card battle template: a three-lane arena, perspective camera, oriented thin-box cards with real thickness edges, mid-flip card sweep, procedural multi-style card faces and backs, booster-pack packaging, per-card border auras, rarity frames, foil holo sheen, stat orbs with bitmap digits, glow lanes and soft floor shadows, spider-silk bindings, per-lane / global play FX, 3D card-interaction pose, and 3D draw-card / pack-opening animations. No GPU, no FFI, no filesystem inside the renderer; it only reads a text scene and writes PNG screenshots with stored DEFLATE.

## Card styles

Each card chooses its face and back style with `style`:

| style | name | face | back |
| --- | --- | --- | --- |
| 0 | `cosmic` | energy rays, diamond emblem, sparkles, holo bands | astrolabe rings + four-point star sigil |
| 1 | `anime` | pastel sky, cel-shaded anime portrait (hair, eyes, blush), ribbon nameplate | pastel waves + large heart + sparkles |
| 2 | `spider` | red/blue web-suit, black web mask, white angular lenses, comic halftone backdrop, black plate with red/blue bars | red radial web field + white spider emblem + blue diamond band + white corner glints |
| 3 | `gilded` | ivory/gold filigree border, arched art window, painterly sun/moon medallion, scroll ribbon | gold astrolabe rings + sun/crescent emblem + compass star |
| 4 | `pixel` | retro pixel-art portrait/landscape, chunky pixel frame, block nameplate | pixel-art crest / grid back |
| 5 | `booster` | booster-pack front (stripes, star emblem, label) | booster-pack back (label + barcode stripes) |

The default scene is a 9:16 portrait board (three lanes stacked vertically, Marvel Snap style): a 135x240 frame showing all six styles across 13 cards (three rows plus depth-staggered bottom hand), with 12 silk strands binding the central flipped card; no floor penetration or 3D intersections.

## Border auras

Each card has an `aura` field (`0..4`) layered into the shading pass on top of the card frame:

| aura | name | effect |
| --- | --- | --- |
| 0 | `none` | no overlay |
| 1 | `ember` | warm ember flames licking the border |
| 2 | `frost` | cool ice crystals / frost rim |
| 3 | `toxic` | green bubbling toxin glow |
| 4 | `radiant` | golden sweeping radiance |

`Stats.auraPixels` counts aura overlay hits; all 4 kinds render pairwise-distinct frames.

## Spider-silk binding effects

`silk` lines in the scene draw 3D strands over cards and floor (parabolic sag, glowing core, anchor knots) in 4 effect kinds, all present in the default scene:

| kind | name | effect |
| --- | --- | --- |
| 0 | `thread` | single silk: anchor knots + sagging curve + cool white glow |
| 1 | `twin cinch` | twin parallel strands (one smooth, one twisted) + anchor knots |
| 2 | `twist lash` | taut twisted lash: shallow sag + helical bright/dark stripes |
| 3 | `beaded barb` | beaded strand: amber beads at 25%/50%/75% + anchor knots |

`Stats` exposes `silkPixels`, `silkCurves`, `silkKnots`.

## Play FX: lane and global

- `lane_fx <lane 0..2> <kind 0..4> <phase>` — single-lane play effects:
  `0` nova gold ring burst, `1` 3D lightning arcs, `2` flame pillar, `3` triple-ring vortex, `4` green heal light.
- `global_fx <kind 0..4> <phase>` — full-board effects:
  `0` aurora ribbons, `1` storm clouds + screen lightning, `2` expanding shockwave, `3` golden rays, `4` void nebula.

`Stats.laneFxPixels` / `Stats.globalFxPixels` count post-process diffs; every kind renders a non-empty, pairwise-distinct frame.

## Card interaction pose

`select <cardIdx> <lift 0..1.2> <yawDelta -60..60>` (idx `-1` disables) lifts and tilts the chosen card, adds a pulsing `SelectRim` border and a 3D floor ring with floating dust (`selectPixels > 0`). The showcase selects the pixel-art hand card "Pixelia".

## 3D animations & showcase

- `src/Anim.wang` builds deterministic 3D animation frames: `DrawFrame` (card flies along an arc from the deck back to the hand while flipping face-up, with spark trail / landing burst), `PackFrame` (booster pack splits into two 3D halves, light beam + sparks, five styles 0..4 fan out flipping face-up), `InteractFrame` (selected hand card lift + rim + floor ring + hover sparks).
- `src/Showcase.wang` renders and saves 7 frames at 112x84: `cardbattle-draw-1/2/3.png`, `cardbattle-pack-1/2/3.png`, `cardbattle-interact.png`, and reports `drawDiffer` / `packDiffer` / `sparks`.

## Run

```bash
wang run src/main.wang
```

Outputs deterministic shots:

- `build/shots/cardbattle-flip-a.png` — portrait rest pose (135x240) with 13 cards, 6 styles, auras, lane FX, global FX and mid-flip central card
- `build/shots/cardbattle-flip-b.png` — +26° flip sweep showing the thick foil edge
- `build/shots/cardbattle-draw-1/2/3.png`, `cardbattle-pack-1/2/3.png`, `cardbattle-interact.png` — 3D animation and interaction showcase frames

## Scene format

```
theme 0                  # 0 cosmic arena, 1 emerald arena
camera ex ey ez tx ty tz fov
lane x z w d             # exactly 3 combat lanes
card name cost power x y z yaw owner rarity style art_r art_g art_b aura
silk ax ay az bx by bz sag thickness kind
lane_fx lane kind phase
global_fx kind phase
select idx lift yawDelta
```

- `yaw` in degrees: `0` faces the camera, `180` shows the back, in-between angles show the thickness edge and foil sheen.
- `owner`: `0` player board, `1` enemy board, `2` player hand, `3` enemy hand (accent palette).
- `rarity`: `0` common, `1` rare, `2` epic (holo bands), `3` legendary (full foil).
- `style`: `0` cosmic, `1` anime, `2` spider, `3` gilded, `4` pixel, `5` booster.
- `aura`: `0` none, `1` ember, `2` frost, `3` toxic, `4` radiant.
- `silk`: 3D strand endpoints, `sag` (0..2.5), `thickness` radius (0.006..0.12), `kind` 0..3.
- `lane_fx` phase and `global_fx` phase are in `[0, 6.2832]`; `select` idx must reference an existing card (or `-1`), lift `0..1.2`, yaw delta `-60..60`.
- `cost` 0..12, `power` 0..99, rendered into the gold and red stat orbs.
- Parse error codes include `bad_card`, `bad_silk`, `bad_lane_fx`, `bad_global_fx`, `bad_select`, `bad_line`.

## Resources

- `src/resources/manifest.json` — template manifest (v0.5.0) and capability list.
- `src/resources/default-scene.txt` — 3 lanes, 13 cards across all six styles/auras, 12 silk bindings (all 4 kinds), 3 lane FX and 1 global FX.
- `tests/resources/sample-scene.txt` — independent emerald fixture: 4 cards, 4 styles/auras, 4 silks (one per kind), 2 lane FX, 1 global FX.

## Public API

- `src/CardScene.wang` — `ParseScene`, `DefaultScene`, `FindFlipIndex`, `StyleName`, `AuraName`, card/lane/silk/FX/scene model.
- `src/CardRender.wang` — `TraceCard`, `ShadeFront`, `ShadeBack`, `ShadeFloor`, `HoloStrength`, `NumberPixel`, `Render`, `StatsNew` (silk/aura/laneFx/globalFx/select counters).
- `src/CardDemo.wang` — `RunDemo`, `DemoReport`.
- `src/Resources.wang` — `ManifestJson`, `ValidateManifest`, `ValidateScene`.
- `src/Anim.wang` — `DrawFrame`, `PackFrame`, `InteractFrame`, `AnimFrame`.
- `src/Showcase.wang` — `RunShowcase`, `ShowReport`.

## Tests

3 test files / 8 cases, VM and native:

```bash
wang test tests/CardTemplate.test.wang
wang test tests/Resources.test.wang
wang test tests/Fixture.test.wang
wang test --native tests/CardTemplate.test.wang
wang test --native tests/Resources.test.wang
wang test --native tests/Fixture.test.wang
```

See [README-CN.md](README-CN.md) for Chinese documentation.
