# BlackEngine-template-PBR

Official BlackEngine PBR rendering template: self-contained Wang software ray tracer, no GPU/FFI.

## Quick Start

```bash
wang run src/main.wang
# outputs build/shots/pbr-yaw-a.png and build/shots/pbr-yaw-b.png
```

Default scene `src/resources/default-scene.txt`: metallic gold sphere, dielectric ceramic sphere, emissive lamp sphere, checkered floor and two directional lights.

## Pipeline

- Analytic ray-sphere / ray-plane nearest hit
- Cook-Torrance: GGX + Smith + Schlick
- Metallic/dielectric F0, hemisphere ambient, emissive
- ACES tone mapping, sRGB encoding, RGB8 framebuffer
- Deterministic frame hash (repeat renders match; yaw change differs) and PNG ShotCheck validation

## Layout

```
src/
  PbrScene.wang   scene model + .txt parser/validator
  PbrRender.wang  PBR ray tracer
  PbrDemo.wang    demo wiring + PNG shots
  Resources.wang  manifest/scene validation
  Frame/Png/ImageIo/ShotCheck/Bits/Wmath.wang  local helper modules
  resources/manifest.json, resources/default-scene.txt
tests/
  PbrTemplate.test.wang, Resources.test.wang, Fixture.test.wang
  resources/sample-scene.txt
```

## Tests

```bash
wang test tests/PbrTemplate.test.wang
wang test --native tests/PbrTemplate.test.wang
wang test tests/Resources.test.wang
wang test --native tests/Resources.test.wang
wang test tests/Fixture.test.wang
wang test --native tests/Fixture.test.wang
```

## Dependencies

Rendering code is self-contained; `Resources.wang` uses `wjson` (`https://github.com/neko233-com/wang-json`, tag `v0.1.0`).

License: MIT
