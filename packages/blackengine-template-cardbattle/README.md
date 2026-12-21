# BlackEngine-template-CardBattle

Self-contained pure-Wang 3D card battle template: a three-lane arena, perspective camera, oriented thin-box cards with real thickness edges, mid-flip card sweep, procedural multi-style card faces and backs, rarity frames, foil holo sheen, stat orbs with bitmap digits, rounded corners, glow lanes and soft floor shadows. No GPU, no FFI, no filesystem inside the renderer; it only reads a text scene and writes PNG screenshots with stored DEFLATE.

## Card styles

Each card chooses its face and back style with `style`:

| style | name | face | back |
| --- | --- | --- | --- |
| 0 | `cosmic` | energy rays, diamond emblem, sparkles, holo bands | astrolabe rings + four-point star sigil |
| 1 | `anime` | pastel sky, cel-shaded anime portrait (hair, eyes, blush), ribbon nameplate | pastel waves + large heart + sparkles |
| 2 | `spider` | red/blue web-suit, black web mask, white angular lenses, comic halftone backdrop, black plate with red/blue bars | red radial web field + white spider emblem + blue diamond band + white corner glints |
| 3 | `gilded` | ivory/gold filigree border, arched art window, painterly sun/moon medallion, scroll ribbon | gold astrolabe rings + sun/crescent emblem + compass star |

The default scene showcases all four styles in one 160x120 frame, with 12 silk strands binding the central card.

## Spider-silk binding effects

`silk` lines in the scene draw 3D strands over cards and floor (parabolic sag, glowing core, anchor knots) in 4 effect kinds, all present in the default scene:

| kind | name | effect |
| --- | --- | --- |
| 0 | `thread` | single silk: anchor knots + sagging curve + cool white glow |
| 1 | `twin cinch` | twin parallel strands (one smooth, one twisted) + anchor knots |
| 2 | `twist lash` | taut twisted lash: shallow sag + helical bright/dark stripes |
| 3 | `beaded barb` | beaded strand: amber beads at 25%/50%/75% + anchor knots |

`Stats` exposes `silkPixels`, `silkCurves`, `silkKnots`. Tests verify all 4 kinds render pairwise-distinct frames, thicker strands touch more pixels, sag changes the curve, and anchor/mid-curve pixels are bright at projected world positions.

## Run

```bash
wang run src/main.wang
```

Outputs deterministic 160x120 shots:

- `build/shots/cardbattle-flip-a.png` — rest pose with the legendary cosmic card mid-flip over the centre lane
- `build/shots/cardbattle-flip-b.png` — +26° flip sweep showing the thick foil edge

## Scene format

```
theme 0                  # 0 cosmic arena, 1 emerald arena
camera ex ey ez tx ty tz fov
lane x z w d             # exactly 3 combat lanes
card name cost power x y z yaw owner rarity style art_r art_g art_b
silk ax ay az bx by bz sag thickness kind
```

- `yaw` in degrees: `0` faces the camera, `180` shows the back, in-between angles show the thickness edge and foil sheen.
- `owner`: `0` player board, `1` enemy board, `2` player hand, `3` enemy hand (accent palette).
- `rarity`: `0` common, `1` rare, `2` epic (holo bands), `3` legendary (full foil).
- `style`: `0` cosmic, `1` anime, `2` spider, `3` gilded.
- `silk`: 3D strand endpoints, `sag` (0..2.5), `thickness` radius (0.006..0.12), `kind` 0..3.
- `cost` 0..12, `power` 0..99, rendered into the gold and red stat orbs.

## Resources

- `src/resources/manifest.json` — template manifest and capability list.
- `src/resources/default-scene.txt` — 3 lanes, 9 cards across all four styles, 12 silk bindings (all 4 kinds) to the arena and neighbouring cards.
- `tests/resources/sample-scene.txt` — independent emerald fixture, 4 cards, 4 styles, 4 silks (one per kind).
- `tests/resources/sample-scene.txt` — independent emerald fixture, 4 cards, 4 styles.

## Public API

- `src/CardScene.wang` — `ParseScene`, `DefaultScene`, `FindFlipIndex`, `StyleName`, card/lane/scene model.
- `src/CardRender.wang` — `TraceCard`, `ShadeFront`, `ShadeBack`, `ShadeFloor`, `HoloStrength`, `NumberPixel`, `Render`, `StatsNew` (with silkPixels/silkCurves/silkKnots).
- `src/CardDemo.wang` — `RunDemo`, `DemoReport`.
- `src/Resources.wang` — `ManifestJson`, `ValidateManifest`, `ValidateScene`.

## Tests

3 test files / 6 cases, VM and native:

```bash
wang test tests/CardTemplate.test.wang
wang test tests/Resources.test.wang
wang test tests/Fixture.test.wang
wang test --native tests/CardTemplate.test.wang
wang test --native tests/Resources.test.wang
wang test --native tests/Fixture.test.wang
```

See [README-CN.md](README-CN.md) for Chinese documentation.