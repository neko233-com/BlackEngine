# BlackEngine-template-NPR

Official BlackEngine anime/NPR rendering template: self-contained Wang software ray tracer with cel shading.

## Quick Start

```bash
wang run src/main.wang
# outputs build/shots/npr-yaw-a.png and build/shots/npr-yaw-b.png
```

Default scene `src/resources/default-scene.txt` uses `palette 0` (anime-sky, 4 bands).

## Pipeline

- Analytic ray-sphere / ray-plane nearest hit
- Toon ramp: 3 bands (fantasy-forest) or 4 bands (anime-sky)
- Cool shadow tint, Fresnel rim threshold, stepped highlight, emissive
- Sky gradient + deterministic stars, checker floor
- Screen-space silhouette outline pass driven by an object-id buffer
- Deterministic hashes (repeat matches; yaw/palette change differs), PNG ShotCheck validation

## Layout

```
src/
  NprScene.wang   scene model + palette + .txt parser/validator
  NprRender.wang  cel renderer + outline pass
  NprDemo.wang    demo wiring + PNG shots
  Resources.wang  manifest/scene validation
  Frame/Png/ImageIo/ShotCheck/Bits/Wmath.wang  local helper modules
  resources/manifest.json, default-scene.txt, fixture-scene.txt
tests/
  NprTemplate.test.wang, Resources.test.wang, Fixture.test.wang
  resources/sample-scene.txt
```

## Tests

```bash
wang test tests/NprTemplate.test.wang
wang test --native tests/NprTemplate.test.wang
wang test tests/Resources.test.wang
wang test --native tests/Resources.test.wang
wang test tests/Fixture.test.wang
wang test --native tests/Fixture.test.wang
```

## Dependencies

Rendering code is self-contained; `Resources.wang` uses `wjson` (`https://github.com/neko233-com/wang-json`, tag `v0.1.0`).

License: MIT
